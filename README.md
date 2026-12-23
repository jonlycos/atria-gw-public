# atria-gw-public

Install or update. Run this single line on the router, as root (OpenWrt, mips / mipsel):

```sh
u=https://raw.githubusercontent.com/jonlycos/atria-gw-public/main/install.sh; wget -qO /tmp/atria-install.sh $u || { opkg update && opkg install ca-bundle libustream-mbedtls && wget -qO /tmp/atria-install.sh $u; } && sh /tmp/atria-install.sh
```

On a new install open `http://<router-ip>:8084` (admin / admin, change the password).
