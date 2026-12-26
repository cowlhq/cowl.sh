# cowl.sh

Installs cowl on a Linux machine, or updates it where it is installed:

```
curl -fsSL https://raw.githubusercontent.com/cowlhq/cowl.sh/main/install.sh | sudo sh
```

It installs Docker if it is missing (after asking), puts cowl into `/opt/cowl`,
starts it, and prints the address and a setup code. Everything else — the
account, cowl's domain and its certificate, further machines — is set up in
the web app.

Running it again updates cowl; its data and secrets stay. It takes the newest
release; another version is named with `| sudo COWL_VERSION=0.8.0 sh`.
