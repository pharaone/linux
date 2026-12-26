#!/usr/bin/env python3
# SPDX-License-Identifier: GPL-2.0
"""Check a build made by packaging/markw/build.sh and start it in QEMU.

Usage: test.py OUTPUT_DIRECTORY

QEMU has none of the hardware of the phone. This finds build mistakes, modules
that do not load and crashes at boot or around sleep, nothing more.
"""
import gzip, os, re, shutil, subprocess, sys, tempfile

here = os.path.dirname(os.path.abspath(__file__))
out = os.path.abspath(sys.argv[1])
pkg = out + '/pkg'
errors = []

# Without these the phone would freeze in its sleep, or lose what r2 brought
KEEP = '''CFI LRU_GEN LRU_GEN_ENABLED SUSPEND PSTORE_RAM FORTIFY_SOURCE
HARDENED_USERCOPY SECURITY_LANDLOCK SLAB_FREELIST_HARDENED INIT_STACK_ALL_ZERO
ANDROID_BINDER_IPC_RUST'''.split()


def check(ok, text):
    print(('ok    ' if ok else 'FAIL  ') + text, flush=True)
    if not ok:
        errors.append(text)


def run(*cmd, **kw):
    return subprocess.run(cmd, check=True, **kw)


def read(path):
    with open(path) as f:
        return f.read()


def options(text):
    return dict(re.findall(r'^CONFIG_(\w+)=(.*)$', text, re.M))


def kernel_modules(dtb, moddir):
    """Modules for the enabled nodes of the device tree, dependencies first"""
    dts = run('dtc', '-q', '-I', 'dtb', '-O', 'dts', dtb, stdout=subprocess.PIPE,
              text=True).stdout
    stack, wanted = [], []
    for line in map(str.strip, dts.splitlines()):
        if line.endswith('{'):
            stack.append([[], True])
        elif line == '};':
            compatible, enabled = stack.pop()
            if enabled and all(s[1] for s in stack):
                wanted += compatible
        elif line.startswith('compatible = '):
            stack[-1][0] = [c for s in re.findall(r'"([^"]*)"', line)
                            for c in s.split('\\0')]
        elif line.startswith('status = '):
            stack[-1][1] = '"ok' in line
    alias = {}
    for name, module in re.findall(r'^alias of:N\*T\*C(\S+?) (\S+)$',
                                   read(moddir + '/modules.alias'), re.M):
        alias.setdefault(name, []).append(module)
    deps = {}
    for line in read(moddir + '/modules.dep').splitlines():
        path, rest = line.split(':')
        name = os.path.basename(path).split('.ko')[0].replace('-', '_')
        deps[name] = [path] + rest.split()
    result = []
    for compatible in wanted:
        for module in alias.get(compatible, []):
            for path in reversed(deps.get(module, [])):
                if path not in result:
                    result.append(path)
    return result


def boot(image, moddir, modules, tmp):
    root = tmp + '/root'
    for d in ('proc', 'sys', 'dev', 'm'):
        os.makedirs(root + '/' + d)
    run('aarch64-linux-gnu-gcc', '-static', '-Os', '-o', root + '/init', here + '/init.c')
    names = []
    for path in modules:
        name = os.path.basename(path)
        shutil.copy(moddir + '/' + path, root + '/m/' + name)
        for ext, tool in (('.gz', 'gzip'), ('.xz', 'xz'), ('.zst', 'zstd')):
            if name.endswith(ext):
                run(tool, '-dq', *(['--rm'] if tool == 'zstd' else []), root + '/m/' + name)
                name = name[:-len(ext)]
        names.append(name)
    with open(root + '/m/list', 'w') as f:
        f.write(''.join(n + '\n' for n in names))
    run('sh', '-c', 'cd "$1" && find . | cpio -o -H newc --quiet > "$2"', 'sh',
        root, tmp + '/initrd')
    with gzip.open(image) as src, open(tmp + '/Image', 'wb') as dst:
        shutil.copyfileobj(src, dst)
    log = out + '/qemu.log'
    with open(log, 'wb') as f:
        try:
            subprocess.run(
                ['qemu-system-aarch64', '-M', 'virt', '-cpu', 'cortex-a53', '-smp', '4',
                 '-m', '2G', '-nographic', '-no-reboot', '-net', 'none',
                 '-kernel', tmp + '/Image', '-initrd', tmp + '/initrd', '-append',
                 'console=ttyAMA0 panic=-1 printk.devkmsg=on'], stdin=subprocess.DEVNULL, stdout=f,
                stderr=subprocess.STDOUT, timeout=900)
        except subprocess.TimeoutExpired:
            errors.append('the emulator did not finish in 15 minutes')
    with open(log, errors='replace') as f:
        return f.read().replace('\r', '')


def main():
    want = options(read(here + '/../config-7.4.0-msm8953'))
    have = options(read(pkg + '/boot/config'))
    lost = sorted(k for k in KEEP if have.get(k) != want.get(k) or k not in want)
    check(not lost, 'important kernel options kept' + ''.join(' -' + k for k in lost))
    for name in sorted(k for k, v in want.items() if v in ('y', 'm') and k not in have):
        print('note  option gone: ' + name)

    release = read(pkg + '/usr/share/kernel/postmarketos-qcom-msm8953/kernel.release').strip()
    moddir = pkg + '/usr/lib/modules/' + release
    dtb = pkg + '/boot/dtbs/qcom/msm8953-xiaomi-markw.dtb'
    check(os.path.isfile(moddir + '/modules.dep'), 'modules of ' + release)
    check(os.path.isfile(dtb), 'device tree of the phone')
    if errors:
        return
    modules = kernel_modules(dtb, moddir)

    with tempfile.TemporaryDirectory() as tmp:
        log = boot(pkg + '/boot/vmlinuz', moddir, modules, tmp)
    res = dict(re.findall(r'\bTEST (\w+) (.*)$', log, re.M))
    check(res.get('end') == '1', 'boots and gets to the end of the test')
    check(res.get('release') == release, 'runs %s' % res.get('release'))
    check(res.get('modules_bad') == '0' and int(res.get('modules_ok', 0)) >= 60,
          '%s modules loaded, %s failed' % (res.get('modules_ok'), res.get('modules_bad')))
    check(res.get('sleep_success') == '2' and res.get('sleep_fail') == '0',
          'sleep: %s ok, %s failed' % (res.get('sleep_success'), res.get('sleep_fail')))
    check(res.get('lru_gen', '0x0000') != '0x0000', 'MGLRU on')
    check('landlock' in res.get('lsm', ''), 'Landlock on')
    trouble = re.findall(r'^.*(?:CFI failure|BUG:|Oops|WARNING:|Kernel panic|Call trace|'
                         r'usercopy:|fortify).*$', log, re.M)
    check(not trouble, 'no kernel faults')
    for line in trouble[:20]:
        print('      ' + line)


main()
print('\nRESULT: ' + ('FAILED' if errors else 'passed'))
sys.exit(bool(errors))
