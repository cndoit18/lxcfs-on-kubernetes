# Copyright Yinan Li <cndoit18@outlook.com>
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#      http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.
REGISTRY := ghcr.io/cndoit18

GIT_COMMIT ?= $(shell git rev-parse HEAD)
APP_VERSION ?= $(shell git describe --abbrev=5 --dirty --tags --always)
IMAGE_TAGS := $(APP_VERSION:v%=%)
IMAGE_NAME := lxcfs-manager
AGENT_IMAGE_NAME := lxcfs-agent
LXCFS ?= 5.0.4
BUILD_TAG := dev

REPO = $(shell go list -m)
GOLDFLAGS="-X '$(REPO)/version.AppVersion=$(APP_VERSION)' -X '$(REPO)/version.GitCommit=$(GIT_COMMIT)'"

fmt:
	go fmt ./...

vet:
	go vet ./...

lint:
	$(GOLANGCI_LINT) run --timeout 2m0s ./...

# Generate code
generate: helm-generate docs ## Generate code, charts...

.PHONY: docker-build
docker-build: ## Build image
	docker build . -f Dockerfile --build-arg GOLDFLAGS=${GOLDFLAGS} -t $(REGISTRY)/$(IMAGE_NAME):$(BUILD_TAG)
	docker build . -f Dockerfile.agent --build-arg LXCFS=$(LXCFS) -t $(REGISTRY)/$(AGENT_IMAGE_NAME):$(BUILD_TAG)
	set -e; \
		for tag in $(IMAGE_TAGS); do \
			docker tag $(REGISTRY)/$(IMAGE_NAME):$(BUILD_TAG) $(REGISTRY)/$(IMAGE_NAME):$${tag}; \
			docker tag $(REGISTRY)/$(AGENT_IMAGE_NAME):$(BUILD_TAG) $(REGISTRY)/$(AGENT_IMAGE_NAME):$${tag}; \
	done

.PHONY: docker-push
docker-push: ## Push image
	set -e; \
		for tag in $(IMAGE_TAGS); do \
			docker push $(REGISTRY)/$(IMAGE_NAME):$${tag}; \
			docker push $(REGISTRY)/$(AGENT_IMAGE_NAME):$${tag}; \
	done

.PHONY: helm-push
helm-push: cr
	$(CR) index --config .github/.cr.yaml  --push

BIN ?= $(CURDIR)/.bin

$(BIN):
	mkdir -p "$(BIN)"

.PHONY: dev-tools
dev-tools: \
	golangci-lint \
	helm-docs \
	cr

# find or download golangci-lint
# download golangci-lint if necessary
GOLANGCI_LINT := $(BIN)/golangci-lint
GOLANGCI_LINT_VERSION := 1.33.0

.PHONY: golangci-lint
golangci-lint:
	@$(GOLANGCI_LINT) version --format short 2>&1 \
		| grep '$(GOLANGCI_LINT_VERSION)' > /dev/null \
	|| rm -f $(GOLANGCI_LINT)
	@$(MAKE) $(GOLANGCI_LINT)

$(GOLANGCI_LINT):
	$(MAKE) $(BIN)
	# https://golangci-lint.run/usage/install/#linux-and-windows
	curl -sSfL https://raw.githubusercontent.com/golangci/golangci-lint/master/install.sh \
		| sh -s -- -b $(BIN) 'v$(GOLANGCI_LINT_VERSION)'

# find helm or raise an error
.PHONY: helm
helm:
ifeq (, $(shell which helm 2> /dev/null))
	$(error Helm not found. Please install it: https://helm.sh/docs/intro/install/#from-script)
HELM=helm-not-found
else
HELM=$(shell which helm 2> /dev/null)
endif

# find or download chart-releaser
CR_VERSION := 1.2.1
CR := $(BIN)/cr

.PHONY: cr
cr:
	@$(CR) version --short 2>&1 \
		| grep 'v$(CR_VERSION)' > /dev/null \
	|| rm -f $(CR)
	@$(MAKE) $(CR)

$(CR):
	$(MAKE) $(BIN)
	curl -sSL "https://github.com/helm/chart-releaser/releases/download/v$(CR_VERSION)/chart-releaser_$(CR_VERSION)_$$(go env GOOS)_$$(go env GOARCH).tar.gz" \
		| tar -xzC '$(BIN)' cr

# find or download helm-docs
HELM_DOCS_VERSION := 1.11.0
HELM_DOCS := $(BIN)/helm-docs

.PHONY: helm-docs
helm-docs:
	@$(HELM_DOCS) --version 2>&1 \
		| grep '$(HELM_DOCS_VERSION)' > /dev/null \
	|| rm -f $(HELM_DOCS)
	@$(MAKE) $(HELM_DOCS)

# release assets follow goreleaser's {{ .Os }}_{{ .Arch }} naming (Darwin/Linux, x86_64)
$(HELM_DOCS):
	$(MAKE) $(BIN)
	os="$$(go env GOOS)"; arch="$$(go env GOARCH)"; \
	case "$$os" in darwin) os=Darwin ;; linux) os=Linux ;; windows) os=Windows ;; esac; \
	case "$$arch" in amd64) arch=x86_64 ;; esac; \
	curl -sSL "https://github.com/norwoodj/helm-docs/releases/download/v$(HELM_DOCS_VERSION)/helm-docs_$(HELM_DOCS_VERSION)_$${os}_$${arch}.tar.gz" \
		| tar -xzC '$(BIN)' helm-docs

####################
#    Helm chart    #
####################

RELEASE_VERSION ?= $(APP_VERSION:v%=%)
CHARTS_DIRECTORY := charts
CHART_PROJECT_PATH := $(CHARTS_DIRECTORY)/lxcfs-on-kubernetes

define UPDATE_CHART_YAML
s#version: .*#version: $(RELEASE_VERSION)#
s#appVersion: .*#appVersion: $(RELEASE_VERSION)#
endef

define UPDATE_VALUES_YAML
s#lxcfs-manager:.*#lxcfs-manager:v$(RELEASE_VERSION)#
s#lxcfs-agent:.*#lxcfs-agent:v$(RELEASE_VERSION)#
endef

export UPDATE_CHART_YAML
export UPDATE_VALUES_YAML
$(CHARTS_DIRECTORY)/lxcfs-on-kubernetes-$(RELEASE_VERSION).tgz: helm
	trap 'mv -f $(CHART_PROJECT_PATH)/Chart.yaml.bak $(CHART_PROJECT_PATH)/Chart.yaml; mv -f $(CHART_PROJECT_PATH)/values.yaml.bak $(CHART_PROJECT_PATH)/values.yaml' EXIT; \
	sed -i.bak -E "$$UPDATE_CHART_YAML" $(CHART_PROJECT_PATH)/Chart.yaml; \
	sed -i.bak -E "$$UPDATE_VALUES_YAML" $(CHART_PROJECT_PATH)/values.yaml; \
	$(HELM) package $(CHART_PROJECT_PATH) \
		--version $(RELEASE_VERSION) \
		--app-version $(RELEASE_VERSION) \
		--destination $(CHARTS_DIRECTORY)

.PHONY: helm-generate
helm-generate: $(CHARTS_DIRECTORY)/lxcfs-on-kubernetes-$(RELEASE_VERSION).tgz

.PHONY: docs
docs: helm-docs ## Generate charts/lxcfs-on-kubernetes/README.md from values.yaml
	$(HELM_DOCS) --chart-search-root $(CHARTS_DIRECTORY)

.DEFAULT_GOAL := help
.PHONY: help
help: ## Show this help screen.
	@echo 'Usage: make <OPTIONS> ... <TARGETS>'
	@echo ''
	@echo 'Available targets are:'
	@echo ''
	@awk 'BEGIN {FS = ":.*##"; printf "\nUsage:\n  make \033[36m<target>\033[0m\n"} /^[a-zA-Z0-9_-]+:.*?##/ { printf "  \033[36m%-25s\033[0m %s\n", $$1, $$2 } /^##@/ { printf "\n\033[1m%s\033[0m\n", substr($$0, 5) } ' $(MAKEFILE_LIST)