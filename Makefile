# ---------- Dev environment ----------
DC = docker compose

.PHONY: setup up down build restart logs sh artisan composer npm test fresh

setup: ## First run: .env, build, deps, key, migrate, assets
	@test -f .env || cp .env.example .env
	@sed -i.bak -e "s/^HOST_UID=.*/HOST_UID=$$(id -u)/" -e "s/^HOST_GID=.*/HOST_GID=$$(id -g)/" .env && rm -f .env.bak
	$(DC) build
	$(DC) run --rm --no-deps app composer install
	@grep -q '^APP_KEY=base64' .env || $(DC) run --rm --no-deps app php artisan key:generate
	$(DC) up -d
	$(DC) exec app php artisan migrate
	$(DC) exec app php artisan storage:link
	$(DC) run --rm node npm install
	$(DC) run --rm node npm run build

up:       ; $(DC) up -d
down:     ; $(DC) down
build:    ; $(DC) build
restart:  ; $(DC) restart app queue scheduler
logs:     ; $(DC) logs -f
sh:       ; $(DC) exec app bash
artisan:  ; $(DC) exec app php artisan $(cmd)
composer: ; $(DC) exec app composer $(cmd)
npm:      ; $(DC) run --rm --service-ports node npm $(cmd)
test:     ; $(DC) exec app php artisan test
fresh:    ; $(DC) exec app php artisan migrate:fresh --seed

# ---------- Production images ----------
# make image                            -> build app+web for this machine, load into local docker
# make image-push TAG=v1.0.0            -> multi-arch (amd64 + arm64/Raspberry Pi), push to registry
# make image-save PLATFORM=linux/arm64  -> build for the Pi into .tar files (`docker load -i` on the Pi)
IMAGE     ?= ghcr.io/lucasdopradotozzi/laravel-docker
TAG       ?= latest
PLATFORMS ?= linux/amd64,linux/arm64
PLATFORM  ?= linux/arm64
BUILD      = docker buildx build -f docker/php/Dockerfile

.PHONY: buildx-setup image image-push image-save

buildx-setup: ## One-time: QEMU emulation + a multi-arch builder
	docker run --privileged --rm tonistiigi/binfmt --install arm64,arm
	docker buildx inspect multiarch >/dev/null 2>&1 || docker buildx create --name multiarch
	docker buildx use multiarch

image:
	$(BUILD) --target prod -t $(IMAGE)-app:$(TAG) --load .
	$(BUILD) --target web  -t $(IMAGE)-web:$(TAG) --load .

image-push:
	$(BUILD) --platform $(PLATFORMS) --target prod -t $(IMAGE)-app:$(TAG) --push .
	$(BUILD) --platform $(PLATFORMS) --target web  -t $(IMAGE)-web:$(TAG) --push .

image-save:
	$(BUILD) --platform $(PLATFORM) --target prod -t $(IMAGE)-app:$(TAG) -o type=docker,dest=app-$(TAG).tar .
	$(BUILD) --platform $(PLATFORM) --target web  -t $(IMAGE)-web:$(TAG) -o type=docker,dest=web-$(TAG).tar .
