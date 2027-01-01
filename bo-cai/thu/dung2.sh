V=~/.cache/penta-thu; R=$V/goc; D=~/pentaos-shell/system
. $D/cai-moi-hdd.sh; D=~/pentaos-shell/system; . $D/may-moi.sh; set +e
rm -rf $R/home/pentaos; copy_home "" $R pentaos; echo home=$?; may_moi_tep $R pentaos $D; echo tep=$?; chown -R -h 1000:1000 $R/home/pentaos; ls $R/home/pentaos; tail -c 60 $R/etc/kernel/cmdline
