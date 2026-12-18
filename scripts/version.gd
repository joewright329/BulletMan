extends RefCounted
## Which copy of the game this is. tools/build_zip.sh stamps BUILD with the git
## commit, so the lobby can tell friends when their copy doesn't match the host's.
## "dev" means unstamped (running from the code): dev copies only match each other.

const BUILD := "dev"
