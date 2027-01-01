#!/usr/bin/env bash
#
unset HISTFILE
#
## Create required directories
#
mkdir -p ~/bin
#
## Adjust the Cygwin packages cache path
#
pkg_cache_dir=$(cygpath -w "$LFTP4WIN_ROOT/.pkg-cache")
#
sed -ri 's#(.*)\.pkg-cache$#'"\t${pkg_cache_dir//\\/\\\\}"'#' /etc/setup/setup.rc
#
## Say where the home folder is, for ssh and others that ask for the home of the account and not for HOME
#
# At each start, because the folder can be moved. In nsswitch.conf %_ is a space and %% a percent sign. It cannot hold a name with a #
#
account_home="${HOME//%/%%}"
account_home="${account_home// /%_}"
[[ "$account_home" == *'#'* ]] && account_home='env'
account_file="# Written by LFTP4WIN at each start. Cygwin takes the user and group from
# Windows, and the home folder is the one of this install.
passwd: db
group: db
db_home: $account_home
db_shell: /bin/bash"
[[ "$(cat /etc/nsswitch.conf 2> /dev/null)" == "$account_file" ]] || printf '%s\n' "$account_file" > /etc/nsswitch.conf
#
## Installing apt-cyg package manager to home folder ~/bin
#
# This one version, checked by its hash, and only when it is not there yet
#
if [[ ! -s ~/bin/apt-cyg ]]; then
    apt_cyg_url="https://raw.githubusercontent.com/kou1okada/apt-cyg/28cc56ae7b559785d78c80340435b267292d0285/apt-cyg"
    apt_cyg_sha256="28e99c11f6e50390d3e0d3b774c46b80d586b61695b9ec08e0edd957de7ea0f6"
    rm -f ~/bin/apt-cyg
    if curl -q -fsSL --proto =https --tlsv1.2 -o ~/bin/apt-cyg.new "$apt_cyg_url" && [[ "$(sha256sum < ~/bin/apt-cyg.new)" == "$apt_cyg_sha256 "* ]]; then
        mv -f ~/bin/apt-cyg.new ~/bin/apt-cyg
    else
        rm -f ~/bin/apt-cyg.new
        echo "apt-cyg could not be downloaded, or is not the file it should be. The next start tries again."
    fi
fi
#
set HISTFILE
