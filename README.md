# XC_DM release files

Build files for XC_DM (self-hosted XC_VM 2.7.4, Ubuntu 24.04). The code is on branch `xc_dm`.

## v018
- `xc_vm-selfhosted-v018.run` (installer, 224 MB): too large for a git file; it is attached to the GitHub Release `xc_dm-v018`. Check it with `xc_vm-selfhosted-v018.run.sha256` (here).
- `xc_vm-selfhosted-v018-hotfix-main.tar.gz`: update a v017 MAIN: `tar xzf xc_vm-selfhosted-v018-hotfix-main.tar.gz -C / --no-overwrite-dir`
- `xc_vm-selfhosted-v018-hotfix-lb.tar.gz`: the same on each load balancer.
- `xc_vm-selfhosted-v018.zip`: build kit (patches, build scripts, open fanout daemon source).

Changes: v015 fanout daemon open-1.0.3 (memory leak fixed) · v016 dashboard bandwidth, bulk server delete fix · v017 two fewer database round trips per play request · v018 TCP initial window 32 (faster stream start).

AGPL-3.0; keeps the Vateron Media attribution (section 7b).
