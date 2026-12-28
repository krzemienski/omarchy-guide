about="developer packages from Homebrew: command line tools, containers and clouds, languages, editors"
recommended=yes
# The lists are in setup/lists/mac. Removing leaves packages alone: other things may need them by now.
steps() {
  step "command line tools" packages cli
  step "containers and clouds" packages containers-cloud
  step "docker finds its compose and buildx commands" json mac/docker.json .docker/config.json
  step "languages and build tools" packages languages
  step "editors and terminals" packages editors
}
