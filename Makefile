.DEFAULT_GOAL := help

.FORCE:

##@ Home Manager

switch:  ## Run home-manager switch for $USER
	home-manager switch --flake .#$$USER --impure -b backup

##@ Check

check:  ## Build config without creating result links
	nix build --impure .#homeConfigurations.$$USER.activationPackage --no-link

help: .FORCE  ## Show this help
	@awk 'BEGIN {FS = ":.*##"; printf "\nUsage:\n  make [target]\n\n"} /^[a-zA-Z_/-]+:.*?##/ { printf "  \033[36m%-20s\033[0m %s\n", $$1, $$2 } /^##@/ { printf "\n\033[1m%s\033[0m\n", substr($$0, 5) }' $(MAKEFILE_LIST)
