# atria-gw-public

Run on the router, as root (same command to install or update):

```sh
wget -qO- https://raw.githubusercontent.com/jonlycos/atria-gw-public/main/install.sh | sh
```

If `wget` cannot open HTTPS (stock OpenWrt 19.07), run this from your computer instead:

```sh
curl -fsSL https://raw.githubusercontent.com/jonlycos/atria-gw-public/main/install.sh | ssh root@192.168.1.1 sh
```
