#!/usr/bin/env python3
"""Self-hosted: the open XC_VM class is loaded with php.ini auto_prepend_file, so
get_included_files()[0] is Core/Compat/xc_vm_core.php in every request.
2.7.4 uses that first entry to tell a real post.php request (form submit) from
the footer's include of it, and to name the page; with the prepend it saw
"xc_vm_core", so every admin form save failed ("An error occured while
processing your request.") and the direct-access guards of header/menu/footer
never fired. Leave the prepended file out wherever the included files are read."""
import sys

R = sys.argv[1].rstrip('/') + '/src/'
FILES = "array_values(array_diff(get_included_files(), [realpath((string) ini_get('auto_prepend_file') ?: '/nonexistent')]))"


def edit(path, old, new, count=1):
    p = R + path
    s = open(p, encoding='utf-8').read()
    n = s.count(old)
    if n != count:
        sys.exit(f"MISMATCH {path}: expected {count}, found {n}\n---\n{old}")
    open(p, 'w', encoding='utf-8').write(s.replace(old, new))
    print("ok", path)


edit('Public/Views/admin/post.php',
     "|| realpath((string) (get_included_files()[0] ?? '')) === realpath(__FILE__)) ? 1 : 2;",
     "|| realpath((string) (" + FILES + "[0] ?? '')) === realpath(__FILE__)) ? 1 : 2;")
edit('Core/Util/AdminHelpers.php',
     "return strtolower(basename(get_included_files()[0], '.php'));",
     "return strtolower(basename((string) (" + FILES + "[0] ?? ''), '.php'));")
for f in ['Public/Views/admin/footer.php', 'Public/Views/admin/menu.php', 'Public/Views/admin/header.php',
          'Public/Views/layouts/reseller/footer.php', 'Public/Views/layouts/reseller/menu.php',
          'Public/Views/layouts/reseller/header.php']:
    edit(f, "if (count(get_included_files()) == 1) {", "if (count(" + FILES + ") == 1) {")
print("ALL OK")
