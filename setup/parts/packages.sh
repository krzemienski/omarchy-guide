about="developer packages: command line tools, containers and clouds, languages, editors"
recommended=yes
# The lists are in setup/lists/packages. Removing leaves packages alone: other things may need them by now.
steps() {
  step "command line tools" packages packages/cli
  step "containers and clouds" packages packages/containers-cloud
  step "languages and build tools" packages packages/languages
  step "editors and terminals" packages packages/editors
}
