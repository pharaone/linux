// SPDX-License-Identifier: GPL-2.0-only
/*
 * ROHM BU64244GWZ voice coil motor driver for camera autofocus lenses.
 *
 * The chip has no register addresses: every transfer is one 16 bit word, sent
 * most significant byte first, with the register number in bits 13 to 11.
 */

#include <linux/bits.h>
#include <linux/bitfield.h>
#include <linux/delay.h>
#include <linux/i2c.h>
#include <linux/mod_devicetable.h>
#include <linux/module.h>
#include <linux/pm_runtime.h>
#include <linux/regulator/consumer.h>
#include <linux/unaligned.h>

#include <media/v4l2-async.h>
#include <media/v4l2-ctrls.h>
#include <media/v4l2-device.h>
#include <media/v4l2-subdev.h>

#define BU64244_PS		BIT(15)		/* 0: standby */
#define BU64244_EN		BIT(14)		/* 0: output off */
#define BU64244_REG		GENMASK(13, 11)
#define BU64244_ISRC		BIT(10)		/* ringing compensation */
#define BU64244_DATA		GENMASK(9, 0)

#define BU64244_REG_TARGET	0
#define BU64244_REG_TIMING	1
#define BU64244_REG_POINT_A	2
#define BU64244_REG_POINT_B	3
#define BU64244_REG_STEP	4

#define BU64244_TIMING_FREQ	GENMASK(7, 3)	/* 45 Hz + 5 Hz per unit */
#define BU64244_TIMING_SLEW	GENMASK(1, 0)	/* 3: fastest */
#define BU64244_STEP_SIZE	GENMASK(7, 5)	/* DAC codes */
#define BU64244_STEP_TIME	GENMASK(4, 0)	/* 50 us per unit */

#define BU64244_MAX_POS		1023

/*
 * Mechanical settings, as used by the vendor for the Xiaomi Redmi 4 Prime:
 * below point A the lens rests on its stop, above point B it floats.
 */
#define BU64244_POINT_A		136
#define BU64244_POINT_B		205

/* Software ramp used to put the lens down on its stop without a knock */
#define BU64244_RAMP_CODES	8
#define BU64244_RAMP_DELAY_US	1000
#define BU64244_SETTLE_MS	25

static bool force;
module_param(force, bool, 0444);
MODULE_PARM_DESC(force, "Drive the actuator even if it was not recognised");

static const char * const bu64244_supply_names[] = { "vcc", "vio" };

struct bu64244 {
	struct i2c_client *client;
	struct regulator_bulk_data supplies[ARRAY_SIZE(bu64244_supply_names)];
	struct v4l2_subdev sd;
	struct v4l2_ctrl_handler hdl;
	struct v4l2_ctrl *focus;

	bool usable;
	/* Protected by the control handler lock */
	unsigned int users;
	bool active;
	/* Requested position, and the one last sent to the chip */
	u16 target;
	u16 pos;
};

static inline struct bu64244 *sd_to_bu64244(struct v4l2_subdev *sd)
{
	return container_of(sd, struct bu64244, sd);
}

static int bu64244_write(struct bu64244 *lens, u16 flags, u8 reg, u16 data)
{
	u8 buf[2];
	int ret;

	put_unaligned_be16(flags | FIELD_PREP(BU64244_REG, reg) |
			   FIELD_PREP(BU64244_DATA, data), buf);

	ret = i2c_master_send(lens->client, buf, sizeof(buf));
	if (ret < 0)
		return ret;

	return ret == sizeof(buf) ? 0 : -EIO;
}

static int bu64244_read(struct bu64244 *lens, u16 *status)
{
	u8 buf[2];
	int ret;

	ret = i2c_master_recv(lens->client, buf, sizeof(buf));
	if (ret < 0)
		return ret;
	if (ret != sizeof(buf))
		return -EIO;

	*status = get_unaligned_be16(buf);

	return 0;
}

static int bu64244_set_pos(struct bu64244 *lens, u16 pos)
{
	int ret;

	ret = bu64244_write(lens, BU64244_PS | BU64244_EN | BU64244_ISRC,
			    BU64244_REG_TARGET, pos);
	if (!ret)
		lens->pos = pos;

	return ret;
}

/*
 * The chip damps moves of a floating lens by itself. It does not when the lens
 * is about to touch its stop, so walk down there in small steps.
 */
static int bu64244_move(struct bu64244 *lens, u16 target)
{
	int ret;

	if (target < BU64244_POINT_B && lens->pos > BU64244_POINT_B) {
		ret = bu64244_set_pos(lens, BU64244_POINT_B);
		if (ret)
			return ret;
		msleep(BU64244_SETTLE_MS);
	}

	while (lens->pos > target && lens->pos <= BU64244_POINT_B) {
		ret = bu64244_set_pos(lens, max_t(int, target,
						  lens->pos - BU64244_RAMP_CODES));
		if (ret)
			return ret;
		usleep_range(BU64244_RAMP_DELAY_US, BU64244_RAMP_DELAY_US + 200);
	}

	return lens->pos == target ? 0 : bu64244_set_pos(lens, target);
}

static int bu64244_power_on(struct bu64244 *lens)
{
	int ret;

	ret = regulator_bulk_enable(ARRAY_SIZE(lens->supplies), lens->supplies);
	if (ret)
		return ret;

	/* The chip needs 15 us, the rest is for the supplies to settle */
	usleep_range(1000, 1500);
	lens->pos = 0;

	return 0;
}

static void bu64244_power_off(struct bu64244 *lens)
{
	/* The supplies are often shared, so also stop the chip itself */
	bu64244_write(lens, 0, BU64244_REG_TARGET, 0);
	regulator_bulk_disable(ARRAY_SIZE(lens->supplies), lens->supplies);
}

static int bu64244_runtime_resume(struct device *dev)
{
	struct bu64244 *lens = sd_to_bu64244(dev_get_drvdata(dev));
	int ret;

	ret = bu64244_power_on(lens);
	if (ret)
		return ret;

	/* All of this has to be set before the output is enabled */
	ret = bu64244_write(lens, BU64244_PS, BU64244_REG_TIMING,
			    FIELD_PREP(BU64244_TIMING_FREQ, 9) |	/* 90 Hz */
			    FIELD_PREP(BU64244_TIMING_SLEW, 3));
	if (!ret)
		ret = bu64244_write(lens, BU64244_PS | BU64244_ISRC,
				    BU64244_REG_POINT_A, BU64244_POINT_A);
	if (!ret)
		ret = bu64244_write(lens, BU64244_PS | BU64244_ISRC,
				    BU64244_REG_POINT_B, BU64244_POINT_B);
	if (!ret)
		ret = bu64244_write(lens, BU64244_PS | BU64244_ISRC,
				    BU64244_REG_STEP,
				    FIELD_PREP(BU64244_STEP_SIZE, 1) |
				    FIELD_PREP(BU64244_STEP_TIME, 4));	/* 200 us */
	if (!ret)
		ret = bu64244_move(lens, lens->target);
	if (ret) {
		dev_err(dev, "failed to start: %d\n", ret);
		bu64244_power_off(lens);
	}

	return ret;
}

static int bu64244_runtime_suspend(struct device *dev)
{
	struct bu64244 *lens = sd_to_bu64244(dev_get_drvdata(dev));

	/* Never keep the system awake because of the lens */
	if (bu64244_move(lens, 0))
		dev_warn(dev, "failed to park the lens\n");
	bu64244_power_off(lens);

	return 0;
}

/*
 * Position 0 is the resting position and needs no current. Only power the chip
 * for other positions: libcamera keeps the device open as long as it runs.
 */
static int bu64244_set_ctrl(struct v4l2_ctrl *ctrl)
{
	struct bu64244 *lens = container_of(ctrl->handler, struct bu64244, hdl);
	struct device *dev = &lens->client->dev;
	u16 old = lens->target;
	int ret;

	if (ctrl->id != V4L2_CID_FOCUS_ABSOLUTE)
		return -EINVAL;

	if (!lens->usable)
		return ctrl->val ? -ENODEV : 0;

	lens->target = ctrl->val;

	if (!lens->target) {
		if (lens->active) {
			lens->active = false;
			pm_runtime_put(dev);
		}
		return 0;
	}

	if (!lens->active) {
		ret = pm_runtime_resume_and_get(dev);
		if (ret < 0) {
			lens->target = old;
			return ret;
		}
		lens->active = true;
	}

	ret = bu64244_move(lens, lens->target);
	if (ret)
		lens->target = old;

	return ret;
}

static const struct v4l2_ctrl_ops bu64244_ctrl_ops = {
	.s_ctrl = bu64244_set_ctrl,
};

static int bu64244_open(struct v4l2_subdev *sd, struct v4l2_subdev_fh *fh)
{
	struct bu64244 *lens = sd_to_bu64244(sd);

	v4l2_ctrl_lock(lens->focus);
	lens->users++;
	v4l2_ctrl_unlock(lens->focus);

	return 0;
}

static int bu64244_close(struct v4l2_subdev *sd, struct v4l2_subdev_fh *fh)
{
	struct bu64244 *lens = sd_to_bu64244(sd);

	/* Do not leave the coil powered when nobody is left to release it */
	v4l2_ctrl_lock(lens->focus);
	if (!--lens->users)
		__v4l2_ctrl_s_ctrl(lens->focus, 0);
	v4l2_ctrl_unlock(lens->focus);

	return 0;
}

static const struct v4l2_subdev_internal_ops bu64244_internal_ops = {
	.open = bu64244_open,
	.close = bu64244_close,
};

static const struct v4l2_subdev_ops bu64244_subdev_ops = { };

/*
 * There is no ID register, but the chip reports its power save bit back. Other
 * actuators use the same address and phones come with more than one of them, so
 * do not drive a chip that does not answer like this one.
 *
 * This is not a reason to fail the probe: the sensor waits for its lens, and
 * all cameras of the device wait for the sensor.
 */
static void bu64244_detect(struct bu64244 *lens)
{
	struct device *dev = &lens->client->dev;
	u16 status = 0;
	int ret;

	ret = bu64244_power_on(lens);
	if (ret) {
		dev_warn(dev, "failed to enable supplies: %d\n", ret);
		return;
	}

	ret = bu64244_write(lens, BU64244_PS, BU64244_REG_TARGET, 0);
	if (!ret)
		ret = bu64244_read(lens, &status);

	bu64244_power_off(lens);

	if (ret) {
		dev_warn(dev, "no answer (%d), focus is disabled\n", ret);
		return;
	}

	lens->usable = (status & (BU64244_PS | BU64244_EN)) == BU64244_PS;
	if (lens->usable) {
		dev_info(dev, "found, status %04x\n", status);
	} else {
		dev_warn(dev, "unexpected status %04x, focus is %s\n", status,
			 force ? "enabled anyway" : "disabled");
		lens->usable = force;
	}
}

static int bu64244_probe(struct i2c_client *client)
{
	struct device *dev = &client->dev;
	struct bu64244 *lens;
	unsigned int i;
	int ret;

	lens = devm_kzalloc(dev, sizeof(*lens), GFP_KERNEL);
	if (!lens)
		return -ENOMEM;

	lens->client = client;

	for (i = 0; i < ARRAY_SIZE(bu64244_supply_names); i++)
		lens->supplies[i].supply = bu64244_supply_names[i];

	ret = devm_regulator_bulk_get(dev, ARRAY_SIZE(lens->supplies),
				      lens->supplies);
	if (ret)
		return dev_err_probe(dev, ret, "failed to get supplies\n");

	bu64244_detect(lens);

	v4l2_i2c_subdev_init(&lens->sd, client, &bu64244_subdev_ops);
	lens->sd.internal_ops = &bu64244_internal_ops;
	lens->sd.flags |= V4L2_SUBDEV_FL_HAS_DEVNODE;
	lens->sd.entity.function = MEDIA_ENT_F_LENS;

	v4l2_ctrl_handler_init(&lens->hdl, 1);
	lens->focus = v4l2_ctrl_new_std(&lens->hdl, &bu64244_ctrl_ops,
					V4L2_CID_FOCUS_ABSOLUTE,
					0, BU64244_MAX_POS, 1, 0);
	ret = lens->hdl.error;
	if (ret)
		goto err_free_handler;
	lens->sd.ctrl_handler = &lens->hdl;

	ret = media_entity_pads_init(&lens->sd.entity, 0, NULL);
	if (ret)
		goto err_free_handler;

	pm_runtime_enable(dev);

	ret = v4l2_async_register_subdev(&lens->sd);
	if (ret)
		goto err_disable_pm;

	return 0;

err_disable_pm:
	pm_runtime_disable(dev);
	media_entity_cleanup(&lens->sd.entity);
err_free_handler:
	v4l2_ctrl_handler_free(&lens->hdl);

	return dev_err_probe(dev, ret, "failed to register\n");
}

static void bu64244_remove(struct i2c_client *client)
{
	struct v4l2_subdev *sd = i2c_get_clientdata(client);
	struct bu64244 *lens = sd_to_bu64244(sd);
	struct device *dev = &client->dev;

	v4l2_async_unregister_subdev(sd);

	pm_runtime_disable(dev);
	if (!pm_runtime_status_suspended(dev))
		bu64244_runtime_suspend(dev);
	if (lens->active)
		pm_runtime_put_noidle(dev);
	pm_runtime_set_suspended(dev);

	media_entity_cleanup(&sd->entity);
	v4l2_ctrl_handler_free(&lens->hdl);
}

static DEFINE_RUNTIME_DEV_PM_OPS(bu64244_pm_ops, bu64244_runtime_suspend,
				 bu64244_runtime_resume, NULL);

static const struct of_device_id bu64244_of_match[] = {
	{ .compatible = "rohm,bu64244gwz" },
	{ }
};
MODULE_DEVICE_TABLE(of, bu64244_of_match);

static struct i2c_driver bu64244_driver = {
	.driver = {
		.name = "bu64244",
		.pm = pm_ptr(&bu64244_pm_ops),
		.of_match_table = bu64244_of_match,
	},
	.probe = bu64244_probe,
	.remove = bu64244_remove,
};
module_i2c_driver(bu64244_driver);

MODULE_DESCRIPTION("ROHM BU64244GWZ camera lens actuator driver");
MODULE_LICENSE("GPL");
