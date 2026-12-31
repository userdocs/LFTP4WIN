#!/usr/bin/env bash
#
## Map Current Windows User to root user
#
unset HISTFILE
#
USER_SID="$(mkpasswd -c | cut -d':' -f 5)"
echo "Mapping Windows user '$USER_SID' to cygwin '$USERNAME' in /etc/passwd"
mkgroup -c > /etc/group
echo "$USERNAME:*:1001:$(mkpasswd -c | cut -d':' -f 4):$(mkpasswd -c | cut -d':' -f 5):$HOME:/bin/bash" > /etc/passwd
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
