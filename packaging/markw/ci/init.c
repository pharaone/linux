// SPDX-License-Identifier: GPL-2.0
/* Init of the emulator test: loads the modules of the phone, then sleeps */
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <sys/mount.h>
#include <sys/reboot.h>
#include <sys/syscall.h>
#include <sys/utsname.h>
#include <unistd.h>

static int put(const char *path, const char *val)
{
	int fd = open(path, O_WRONLY), ret;

	if (fd < 0)
		return -errno;
	ret = write(fd, val, strlen(val)) < 0 ? -errno : 0;
	close(fd);
	return ret;
}

static void show(const char *name, const char *path)
{
	char buf[256] = "";
	int fd = open(path, O_RDONLY);

	if (fd >= 0) {
		if (read(fd, buf, sizeof(buf) - 1) < 0)
			buf[0] = 0;
		close(fd);
	}
	buf[strcspn(buf, "\n")] = 0;
	printf("TEST %s %s\n", name, buf);
}

int main(void)
{
	static const char * const levels[] = { "devices", "platform" };
	int ok = 0, bad = 0;
	char line[256], path[300];
	struct utsname u;
	unsigned int i;
	FILE *f;

	mount("proc", "/proc", "proc", 0, 0);
	mount("sysfs", "/sys", "sysfs", 0, 0);
	mount("devtmpfs", "/dev", "devtmpfs", 0, 0);
	mount("securityfs", "/sys/kernel/security", "securityfs", 0, 0);
	uname(&u);
	printf("TEST release %s\n", u.release);

	f = fopen("/m/list", "r");
	while (f && fgets(line, sizeof(line), f)) {
		int fd, ret;

		line[strcspn(line, "\n")] = 0;
		snprintf(path, sizeof(path), "/m/%s", line);
		fd = open(path, O_RDONLY);
		ret = syscall(SYS_finit_module, fd, "", 0);
		if (ret) {
			printf("module %s: %s\n", line, strerror(errno));
			bad++;
		} else {
			ok++;
		}
		close(fd);
	}
	printf("TEST modules_ok %d\nTEST modules_bad %d\n", ok, bad);

	for (i = 0; i < 2; i++) {
		put("/sys/power/pm_test", levels[i]);
		printf("TEST sleep_%s %d\n", levels[i], put("/sys/power/state", "freeze"));
	}
	show("sleep_success", "/sys/power/suspend_stats/success");
	show("sleep_fail", "/sys/power/suspend_stats/fail");
	show("lru_gen", "/sys/kernel/mm/lru_gen/enabled");
	show("lsm", "/sys/kernel/security/lsm");
	printf("TEST end 1\n");
	fflush(stdout);
	sleep(1);
	reboot(RB_POWER_OFF);
}
