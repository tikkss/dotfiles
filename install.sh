#!/bin/bash

dotfiles_base="$(cd $(dirname "$0") && pwd)"

mkdir -p ~/.config/ghostty
mkdir -p ~/.config/git
mkdir -p ~/.config/memo
mkdir -p ~/.config/rex
mkdir -p ~/.vim/colors
ln -snfv $dotfiles_base/.config/git/ignore ~/.config/git/ignore
ln -snfv $dotfiles_base/.config/memo/config.toml ~/.config/memo/config.toml
ln -snfv $dotfiles_base/.config/nvim ~/.config/nvim
ln -snfv $dotfiles_base/.config/starship.toml ~/.config/starship.toml
ln -snfv $dotfiles_base/.gemrc ~/.gemrc
ln -snfv $dotfiles_base/.gitconfig ~/.gitconfig
ln -snfv $dotfiles_base/.gvimrc ~/.gvimrc
ln -snfv $dotfiles_base/.ideavimrc ~/.ideavimrc
ln -snfv $dotfiles_base/.tigrc ~/.tigrc
ln -snfv $dotfiles_base/.tmux.conf ~/.tmux.conf
ln -snfv $dotfiles_base/.vim/colors/railscasts.vim ~/.vim/colors/railscasts.vim
ln -snfv $dotfiles_base/.vimrc ~/.vimrc
ln -snfv $dotfiles_base/.zshrc ~/.zshrc

# for Mac
if [[ `uname -a` =~ Darwin ]]; then
  ln -snfv $dotfiles_base/.config/ghostty/config ~/.config/ghostty/config
  ln -snfv $dotfiles_base/.config/rex/init.lua ~/.config/rex/init.lua
  ln -snfv $dotfiles_base/.zshrc.macos ~/.zshrc.local
  sudo ln -snfv /opt/homebrew/opt/git/share/git-core/contrib/diff-highlight/diff-highlight ~/.local/bin/diff-highlight
  ln -snfv $dotfiles_base/bin/nproc ~/.local/bin/nproc
fi

# for WSL
if [[ `uname -a` =~ Linux && `uname -a` =~ (M|m)icrosoft ]]; then
  userprofile="$(wslpath -u $(wslvar USERPROFILE))"
  appdata="$(wslpath -u $(wslvar APPDATA))"

  mkdir -p $appdata/alacritty
  mkdir -p $appdata/rex
  mkdir -p $userprofile/.config/git
  mkdir -p $userprofile/.config/memo
  mkdir -p $userprofile/.keyhac
  ln -nfv $dotfiles_base/alacritty.toml $appdata/alacritty/
  ln -nfv $dotfiles_base/alacritty.windows.toml $appdata/alacritty/
  ln -nfv $dotfiles_base/.config/appdata/WindowsTerminal/settings.json $appdata/../Local/Packages/Microsoft.WindowsTerminal_8wekyb3d8bbwe/LocalState/settings.json
  ln -nfv $dotfiles_base/.config/git/ignore $userprofile/.config/git/ignore
  ln -snfv $dotfiles_base/.config/memo/config.wsl.toml ~/.config/memo/config.toml
  ln -nfv $dotfiles_base/.config/memo/config.toml $userprofile/.config/memo/config.toml
  ln -nfv $dotfiles_base/.config/rex/init.lua $appdata/rex/
  ln -nfv $dotfiles_base/.gitconfig $userprofile/.gitconfig
  ln -nfv $dotfiles_base/.ideavimrc $userprofile/.ideavimrc
  ln -nfv $dotfiles_base/.keyhac/config.py $userprofile/.keyhac/config.py
  ln -snfv $dotfiles_base/.zshrc.wsl ~/.zshrc.local

  # Build & link diff-highlight
  cd /usr/share/doc/git/contrib/diff-highlight/
  sudo make
  sudo chmod 755 diff-highlight
  sudo ln -snfv /usr/share/doc/git/contrib/diff-highlight/diff-highlight /usr/local/bin/diff-highlight

  # Install starship
  curl -sS https://starship.rs/install.sh | sh -s -- --yes

  # Install ghq
  go install github.com/x-motemen/ghq@latest

  # Install mattn/memo
  go install github.com/mattn/memo@latest

  # Clone or pull rbenv
  if [ -d $RBENV_ROOT ]; then
    cd $RBENV_ROOT && git pull
    cd $RBENV_ROOT/plugins/ruby-build && git pull
  else
    git clone https://github.com/rbenv/rbenv.git $RBENV_ROOT
    mkdir -p $RBENV_ROOT/plugins
    git clone https://github.com/rbenv/ruby-build.git $RBENV_ROOT/plugins/ruby-build
  fi

  # Clone or pull nodenv
  if [ -d $NODENV_ROOT ]; then
    cd $NODENV_ROOT && git pull
    cd $NODENV_ROOT/plugins/node-build && git pull
  else
    curl -fsSL https://raw.githubusercontent.com/nodenv/nodenv-installer/master/bin/nodenv-installer | bash
    mkdir -p $NODENV_ROOT/plugins
    git clone https://github.com/nodenv/node-build.git $NODENV_ROOT/plugins/node-build
  fi

  # Install Yarn without Node.js
  if [ ! -d ~/.yarn ]; then
    curl -sS https://dl.yarnpkg.com/debian/pubkey.gpg | sudo apt-key add -
    echo "deb https://dl.yarnpkg.com/debian/ stable main" | sudo tee /etc/apt/sources.list.d/yarn.list
  fi
  sudo apt update && sudo apt install --no-install-recommends yarn

  # Install zoxide
  curl -sS https://webinstall.dev/zoxide | bash

  # Clone or pull fzf
  if [ -d ~/.fzf ]; then
    cd ~/.fzf && git pull && ./install --bin
  else
    git clone --depth 1 https://github.com/junegunn/fzf.git ~/.fzf
    ~/.fzf/install --all
  fi

  # Install gh
  gh --version > /dev/null 2>&1
  if [ $? -eq 127 ]; then
    type -p curl >/dev/null || sudo apt install curl -y
    curl -fsSL https://cli.github.com/packages/githubcli-archive-keyring.gpg | sudo dd of=/usr/share/keyrings/githubcli-archive-keyring.gpg \
      && sudo chmod go+r /usr/share/keyrings/githubcli-archive-keyring.gpg \
      && echo "deb [arch=$(dpkg --print-architecture) signed-by=/usr/share/keyrings/githubcli-archive-keyring.gpg] https://cli.github.com/packages stable main" | sudo tee /etc/apt/sources.list.d/github-cli.list > /dev/null \
      && sudo apt update \
      && sudo apt install gh -y
  else
    sudo apt update
    sudo apt install gh -y
  fi

  # Install heroku CLI
  heroku --version > /dev/null 2>&1
  if [ $? -eq 127 ]; then
    curl https://cli-assets.heroku.com/install.sh | sh
  fi
fi

# Install vim-plug & plugins
if [ ! -f ~/.vim/autoload/plug.vim ]; then
  curl -fLo ~/.vim/autoload/plug.vim --create-dirs \
    https://raw.githubusercontent.com/junegunn/vim-plug/master/plug.vim
fi
vim -es -N -u ~/.vimrc -i NONE -c 'PlugInstall --sync' -c 'qa'

# Install Sorbet, which nvim uses to read Ruby code
if [[ `uname -a` =~ Darwin ]]; then
  sorbet_file=darwin-arm64.sorbet
  sorbet_sha256=baa8126c0c993bb38a32e2ea5cebc4a4d70394440eb35362b2cac91c534380b0
else
  sorbet_file=linux-x86_64.sorbet
  sorbet_sha256=e7256cc5e056b25f6fa710600ef73f55b45cd4b22d41c833e2153f99f0501ca7
fi
mkdir -p ~/.local/bin
curl -fsSL -o ~/.local/bin/sorbet.download \
  https://github.com/sorbet/sorbet/releases/download/0.6.13735.20261201145927-075179fec/$sorbet_file
if echo "$sorbet_sha256  $HOME/.local/bin/sorbet.download" | shasum -a 256 -c; then
  chmod +x ~/.local/bin/sorbet.download
  mv ~/.local/bin/sorbet.download ~/.local/bin/sorbet
else
  rm -f ~/.local/bin/sorbet.download
fi

# Clone or pull zsh plugins
mkdir -p ~/.zsh.d/plugins
if [ -d ~/.zsh.d/plugins/zsh-autosuggestions ]; then
  cd ~/.zsh.d/plugins/zsh-autosuggestions && git pull
else
  git clone https://github.com/zsh-users/zsh-autosuggestions ~/.zsh.d/plugins/zsh-autosuggestions
fi
if [ -d ~/.zsh.d/plugins/zsh-syntax-highlighting ]; then
  cd ~/.zsh.d/plugins/zsh-syntax-highlighting && git pull
else
  git clone https://github.com/zsh-users/zsh-syntax-highlighting ~/.zsh.d/plugins/zsh-syntax-highlighting
fi

