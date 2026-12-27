# cowl.sh

The scripts that set cowl up, at https://cowl.sh.

## Your own cowl

```
curl -fsSL https://cowl.sh/install.sh | sudo sh
```

Installs cowl on a Linux machine, or updates it where it is installed. It
installs Docker if it is missing (after asking), puts cowl into `/opt/cowl`,
starts it, and prints the address and a setup code. Everything else — the
account, cowl's domain and its certificate, further machines — is set up in
the web app.

Running it again updates cowl; its data and secrets stay. It takes the newest
release; another version is named with `| sudo COWL_VERSION=0.8.0 sh`.

## A machine for a cowl

```
curl -fsSL https://cowl.sh/agent.sh | sudo sh -s -- --server https://cowl.example.com --token …
```

Installs the agent and connects the machine to a cowl, your own or one at
cowl.cloud. "Add machine" there shows the whole command. Without `--server`
and `--token` it updates the agent of a machine that joined before.
