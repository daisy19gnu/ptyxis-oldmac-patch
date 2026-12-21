# timeout を build.sh の 10.11 環境でビルドし、$(PKG)/bin に入れる (scripts/recipes/oldmac-timeout.sh から呼ぶ)
timeout: timeout.c
	cc -Wall -Wextra -O2 -o $@ timeout.c
install: timeout
	mkdir -p $(PKG)/bin
	install -m 755 timeout $(PKG)/bin/timeout
clean:
	rm -f timeout
.PHONY: install clean
