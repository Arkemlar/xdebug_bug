SHELL=/usr/bin/env bash
.PHONY: *
# Оператор ?= берёт значение по-умолчанию если оно не задано хотя-бы одним из следующих способов:
# 1. указать переменную в .env файле (чтобы всегда иметь нужное значение, отличное от того, что указано в Makefile)
# 2. выполнить export VAR=value и потом make (задаст значение на время сессии терминала, приоритетнее чем значение из .env)
# 3. вызвать make таким методом: make РЕЦЕПТ VAR=value (имеет наивысший приоритет)
FORCE ?= false
DEBUG ?= false

help:
	@echo "Makefile commands:"
	@echo "  init                            - Initialize project (run docker/init.sh)"
	@echo "  up                              - Start docker containers"
	@echo "  down                            - Stop and remove docker containers"
	@echo "  stop                            - Stop docker containers"
	@echo "  logs                            - Show docker containers logs"
	@echo "  restart                         - Restart docker containers"
	@echo "  build                           - Build docker images"
	@echo "  ps                              - Show docker containers status"
	@echo "  uexec [DOCKER_SERVICE=php][DEBUG=false]      - User login into docker container"
	@echo "  rexec [DOCKER_SERVICE=php][DEBUG=false]      - Root login into docker container"
	@echo "  check                           - Run code quality checks (php.cs-check php.psalm)"
	@echo "  fix                             - Fix code style issues (php.cs-fix)"
	@echo "  test                            - Run all tests (php.test)"
	@echo "  ...much more see in Makefile..."

init:
	docker/init.sh

ifneq (init,$(MAKECMDGOALS))	# do not process inner directives when target is "init-env"
-include Makefile.local.mk	# place there your own recipes, it is .gitignore-d
include .env
endif

define _timer
	for pc in $$(seq $2 1); do \
        echo -ne " \033[31m $1 $$pc $3\033[0m\r"; \
        sleep 1; \
    done
endef
#timer:
#	$(call _timer,countdown,3,seconds)

up: docker.up
down: docker.down
stop: docker.stop
logs: docker.logs
restart: docker.restart
build: docker.build
ps: docker.ps
uexec: php.uexec
rexec: php.rexec

cc: php.cc
check: php.cs-check php.psalm
fix: php.cs-fix
test: php.test

project.hard-reset-database:
	@echo "This command will delete files and recreate database!"
	@read -p "Are you sure? Press 'y' for yes: " -n 1 yes; \
		 if [ "y" != "$$yes" ]; \
		 then echo " ==> Operation canceled"; false; \
		 else echo " ==> Operation approved"; fi
	@echo "--- Stop docker database ---"
	$(docker-compose) down
	@echo "--- Recreate database ---"
	rm -rf ${DOCKER_VAR_DIR}/database/data
	$(docker-compose) up --detach database
	@echo "--- Create schema and load migrations ---"
	$(docker-compose) up --detach database php
	$(call exec-user,bin/console doctrine:schema:create)
	$(call exec-user,bin/console doctrine:migrations:sync-metadata-storage --no-interaction)
	$(call exec-user,bin/console doctrine:migration:version --add --all)

project.rebuild-and-update:
	@echo "--- Build docker images ---"
	@$(MAKE) docker.build
	@echo "--- Run docker container ---"
	@$(MAKE) docker.up
	@$(MAKE) project.update

project.update:
	@echo "--- Composer validate requirements ---"
	@$(MAKE) php.composer-validate
	@echo "--- Composer install ---"
	@$(MAKE) php.composer-install
	@echo "--- Reset app cache (shared too) ---"
	@$(MAKE) php.reset-app-cache
	@echo "--- Update database ---"
	@$(MAKE) php.doctrine-migration-migrate
	@if $(MAKE) php.doctrine-schema-validate; then \
		echo "Schema OK"; \
	else \
		echo "Your schema is not fully in sync with database"; \
	  	read -p "Do you want to modify database with doctrine:schema:update? Press 'y' for yes: " -n 1 yes; \
			if [ "y" = "$$yes" ]; \
			then \
				echo " ==> Operation approved"; \
				echo "--- Updating database with doctrine:schema:update ---"; \
				$(call _timer,Operation starts in,5,seconds... CTRL+C to abort); \
				echo; \
				$(MAKE) php.doctrine-schema-update FORCE=true; \
			else \
				echo " ==> Operation canceled"; \
			fi \
	fi
	@$(MAKE) php.worker.restart
	@echo "--- Finished! ---"

######### DOCKER #########
docker-compose = docker compose
docker.up:
	$(docker-compose) up --detach --remove-orphans
docker.down:
	$(docker-compose) down --remove-orphans
docker.stop:
	$(docker-compose) stop
docker.restart:
	$(docker-compose) restart
docker.logs:
	$(docker-compose) logs --tail 10 --follow
docker.ps:
	$(docker-compose) ps
docker.watch:
	watch $(docker-compose) ps
docker.build:
	$(docker-compose) build
docker.update:
	$(docker-compose) pull && $(docker-compose) build

nginx.exec:
	$(docker-compose) exec nginx bash
nginx.up:
	$(docker-compose) up --detach nginx
nginx.attach:
	$(docker-compose) up nginx
nginx.logs:
	$(docker-compose) logs --tail 10 --follow nginx
nginx.restart:
	$(docker-compose) restart nginx

database.exec:
	$(docker-compose) exec database bash
database.exec-root:
	$(docker-compose) exec --user root database bash
database.logs:
	$(docker-compose) logs --tail 10 --follow database
database.dump:
	$(docker-compose) exec --no-TTY database bash app_dump
database.restore:
	$(docker-compose) exec --no-TTY database bash app_restore
######### end:DOCKER #########


######### php #########
DOCKER_SERVICE ?= php	# must be equal to docker-compose service
# Если докер есть, но контейнер не запущен - команда будет выполнена во временном контейнере (docker compose run --rm ...)
# Если докер есть и контейнер работает - команда будет выполнена внутри него (docker compose exec ...)
_exec.invocation_method = run
ifneq (,$(shell docker compose ps --quiet --status=running ${DOCKER_SERVICE} 2>/dev/null))
	_exec.invocation_method=exec
endif

define _exec.exec-or-run
	@if [ "$(_exec.invocation_method)" == "run" ]; then ( \
		echo "RUNNING IN NEW CONTAINER"; \
		read -n 1 -p "proceed? ('y' for yes) " ok && [ "$$ok" == "y" ] || exit 0; \
		echo ""; \
		CMD='docker compose run --rm --entrypoint="" $1 ${DOCKER_SERVICE} bash $2'; \
		echo ">> $$CMD"; \
		eval "$$CMD" \
	) fi
	@if [ "$(_exec.invocation_method)" == "exec" ]; then ( \
		echo "EXEC INTO CONTAINER"; \
		CMD='docker compose exec $1 ${DOCKER_SERVICE} bash $2'; \
		echo ">> $$CMD"; \
		eval "$$CMD" \
	) fi
endef

_exec.cmd_args = $(if $1,-c "$1${SUFFIX}",${CMD})
exec-user = $(call _exec.exec-or-run,-u $(shell id -u):${GID} $(DEBUG),$(call _exec.cmd_args,$1))		# jump into container as user
exec-root = $(call _exec.exec-or-run,-u root:root $(DEBUG),$(call _exec.cmd_args,$1))					# jump into container as root
# ${GID} comes from .env file (should be defined!)
# if ${DOCKER_SERVICE} container is running (exec mode):
#exec-user = docker compose exec -u $(shell id -u):${GID} ${DOCKER_SERVICE} bash $1
#exec-root = docker compose exec -u root:root ${DOCKER_SERVICE} bash $1
# if ${DOCKER_SERVICE} container not running (run mode):
#exec-user = docker compose run --rm -u $(shell id -u):${GID} ${DOCKER_SERVICE} bash $1
#exec-root = docker compose run --rm --entrypoint="" -u root:root ${DOCKER_SERVICE} bash $1

# Можно выполнить команду со включенным дебаггером:
# make php.test.verbose DEBUG=true
ifeq (true,$(DEBUG))
	override DEBUG:=-e XDEBUG_TRIGGER=1$(subst _, ,_)
	# subst нужен для подстановки пробела после DEBUG
else
	override DEBUG:=
endif

# Можно дополнить любую команду с помощью SUFFIX:
# make php.test.verbose SUFFIX=tests/Integration/
ifdef SUFFIX
	override SUFFIX:=$(subst _, ,_)${SUFFIX}
	# subst нужен для подстановки пробела перед SUFFIX
endif

# Можно указать параметр CMD чтобы передать через него команду внутрь контейнера:
# make php.uexec CMD="ls -la"
ifdef CMD
	override CMD:=-c "${CMD}"
else
	CMD:=-l		# -l means login shell, this is needed to make bash read /etc/profile
endif

# Инструкция по использованию:
# 1) User login:	make php.uexec		=>		docker compose exec -u 502:3000 php	 sh -l
#
#	Просто войдёт в контейнер и запустит там sh чтобы дальше можно было вызывать в нём свои команды
# 	- контейнер определяется по имени докер сервиса который указан в $DOCKER_SERVICE
#	- если контейнер запущен - то войдёт в него через exec, если не запущен - поднимет временный контейнер через run --rm
#	- после входа выполнит "sh -l" (-l --login 	Start a login shell and load user profile scripts in /etc/profile.d/)
#   Чтобы избежать проблем с правами доступа к файлам когда ими пользуются и внутри и снаружи контейнера, вход будет выполнен:
#	-- от имени пользователя с id=<id вызвавшего скрипт пользователя>
# 	-- с изменённой группой gid=<переменная GID указанная в .env файле, лежащем в той же директории что и этот Makefile>
#       Твой пользователь вовне контейнера (на хосте) должен принадлежать к группе с этим GID (создай группу и добавь к пользователю)
#		Дефолтный пользователь с которым обычно запускается контейнер (когда вызываешь up) должен тоже иметь этот GID (в /etc/passwd)
#
# 2) Root login:	make php.rexec		=>		docker compose exec -u root:root php	 sh -l
#
#	Так же как и в (1), но войдёт в контейнер под рутом (!!! под рутом не надо создать файлы в директории проекта - потом будут проблемы с правами доступа)
#
# 3) CMD argument:		make php.uexec CMD="ls -la" 		=>		docker compose exec -u 502:3000 php	 sh -c "ls -la"
#
# 	Так же как и в (1) войдёт в контейнер, но разово выполнит указанную команду и потом выйдет
#
# 4) Run in container:	make php.test.verbose		=>		docker compose exec -u 502:3000 php	 sh -c "vendor/bin/simple-phpunit --testdox"
#
#	Тут используется тот же принцип, что и в случае с CMD (3), только вместо CMD будет выполнена заранее прописанная команда
#
# 5) SUFFIX argument:	make php.test.verbose SUFFIX=tests/		=>		docker compose exec -u 502:3000 php	 sh -c "vendor/bin/simple-phpunit --testdox tests/"
#
# 	Как видно из примера, SUFFIX добавляет произвольный текст в конец команды, если в тексте есть пробелы, то нужно брать "в кавычки"
#	Работает с командами, которые выглядят как $(call exec-user,<команда>)
#
# 6) DEBUG argument:	make php.test.verbose DEBUG=true		=>	docker compose exec -u 502:3000 php	 sh -c "XDEBUG_TRIGGER=1 vendor/bin/simple-phpunit --testdox"
#
#	Добавляет XDEBUG_TRIGGER=1 перед командой для того чтобы команда отработала со включенным дебагером
#
# 7) DOCKER_SERVICE argument: 	make php.uexec DOCKER_SERVICE=database	=>	docker compose exec -u 502:3000 database sh -l
#
#	Позволяет изменить целевой контейнер и выполнять все описанные ранее действия в контейнере другого докер-сервиса
#
php.uexec:
	$(call exec-user)
php.rexec:
	$(call exec-root)
php.up:
	$(docker-compose) up --detach php
	$(docker-compose) logs php --tail 30 --follow
php.up-attached:
	$(docker-compose) up php
php.build:
	$(docker-compose) build php
php.restart:
	$(docker-compose) restart php
	$(docker-compose) logs php --tail 30 --follow
php.stop:
	$(docker-compose) stop php
php.logs:
	$(docker-compose) logs php --tail 10 --follow php
php.cc:
	$(call exec-user,bin/console cache:clear)
php.clear:
	echo "" > php/var/log/dev.log
	rm -rf php/var/cache/{dev,prod}
php.reset-app-cache:
	$(call exec-user,bin/console cache:pool:clear cache.app_clearer)
php.doctrine-schema-validate:
	$(call exec-user,bin/console doctrine:schema:validate)
php.doctrine-schema-update:
	$(call exec-user,bin/console doctrine:schema:update --dump-sql --complete $(shell [ "$(FORCE)" == "true" ] && echo "--force"))
php.doctrine-schema-recreate:
	@read -p "Are you sure to recreate database? Press 'y' for yes: " -n 1 yes; \
	if [ "y" = "$$yes" ]; \
	then \
		echo " ==> Operation approved"; \
		echo "--- Recreating database with doctrine:schema:drop & doctrine:schema:create ---"; \
		$(call _timer,Operation starts in,5,seconds... CTRL+C to abort); \
		echo; \
	else \
		echo " ==> Operation canceled"; \
		exit 1; \
	fi
	$(call exec-user,bin/console doctrine:schema:drop --force --full-database --env=dev --no-interaction)
	$(call exec-user,bin/console doctrine:schema:create --env=dev --no-interaction)
	$(call exec-user,bin/console doctrine:migrations:sync-metadata-storage --no-interaction)
	$(call exec-user,bin/console doctrine:migration:version --add --all --quiet --no-interaction)
php.doctrine-migration-diff:
	$(call exec-user,bin/console doctrine:migration:diff --no-interaction)
php.doctrine-migration-migrate:
	$(call exec-user,bin/console doctrine:migration:migrate --no-interaction --allow-no-migration --all-or-nothing)
php.doctrine-migration-migrate-down:
	$(call exec-user,bin/console doctrine:migration:migrate prev --no-interaction --allow-no-migration --all-or-nothing)
php.doctrine-fixtures-load:
	-$(call exec-user,bin/console doctrine:fixtures:load -v --purge-with-truncate --env=fixture $(shell [ "$(FORCE)" == "true" ] && echo "--no-interaction"))
php.composer-validate:
	$(call exec-user,composer check-platform-reqs; composer validate)
php.composer-install:
	$(call exec-user,composer check-platform-reqs; composer install)
php.composer-dumpautoload:
	$(call exec-user,composer dumpautoload)
# Worker
php.worker.log:
	$(docker-compose) logs --tail 30 --follow worker
php.worker.debug:
	$(call exec-user,bin/console messenger:consume async -vv)
	#$(docker-compose) run --rm -u $(shell id -u):${GID} $(DEBUG) --interactive worker bash -c "bin/console messenger:consume async -vv"
php.worker.start:
	$(docker-compose) up --detach worker
php.worker.stop: DOCKER_SERVICE=worker # хак который позволяет переопределить переменную
php.worker.stop:
	@if [[ -z $$($(docker-compose) ps -q worker) ]]; then echo "Worker already stopped"; false; fi
	$(call exec-user,bin/console messenger:stop-workers)
	@echo "Waiting for container to stop gracefully"
	@$(docker-compose) wait worker
	@$(docker-compose) stop worker
php.worker.restart:
	@if [[ -n $$($(docker-compose) ps -q worker) ]]; then $(MAKE) php.worker.stop; fi
	@$(docker-compose) start worker
# Code quality tools
php.cs-check:
	$(call exec-user,composer run cs-check)
php.cs-fix:
	$(call exec-user,composer run cs-fix)
php.psalm:
	$(call exec-user,composer run psalm)
# Tests
php.test.reset-db:
	$(call exec-user,bin/console doctrine:schema:drop --force --full-database --env=test --no-interaction)
	$(call exec-user,bin/console doctrine:schema:create --env=test --no-interaction)
	$(call exec-user,bin/console doctrine:fixtures:load --purge-with-truncate --env=test --no-interaction -v)
	$(call exec-user,bin/console cache:pool:clear cache.app_clearer)
php.test.fixtures-load:
	$(call exec-user,bin/console doctrine:fixtures:load --purge-with-truncate --env=test --no-interaction -v)
php.test.verbose: # also use SUFFIX, e.g.: SUFFIX=tests/Integration/   AND/OR   DEBUG, e.g.: DEBUG=true
	$(call exec-user,composer run test -- --testdox)
# Another version> $(call exec-user,vendor/bin/simple-phpunit --testdox)
php.test:
	$(call exec-user,composer run test)
php.test-without-slow:
	$(call exec-user,composer run test -- --exclude-group=slow)
php.test.unit:
	$(call exec-user,composer run test -- --testsuite=unit)
php.test.integration:
	$(call exec-user,composer run test -- --testsuite=integration)
php.test.context:
	$(call exec-user,composer run test -- --testsuite=context)
php.test.php-extension:
	$(call exec-user,composer run test -- --testsuite=php-extension)
######### end:php #########
