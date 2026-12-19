# nginx

Routes HTTP requests by host name. Each entry in `nginx_sites` gets a server
block that proxies to its upstream. Any other name gets 404 from the default
server, so an unknown name never reaches a service.

The whole configuration is one `nginx.conf`, checked with `nginx -t` before it
replaces the old file. As in the bind role, the checksum is recorded after a
successful reload, so an interrupted run reloads on the next run.

A small backend on `127.0.0.1:8008` answers with fixed text. The `proxy`
group sends `nginx_test_name` there, which lets you test DNS and routing before
real services move. After each run the controller requests every site by name
and checks that an unknown name gets 404. TLS comes later.

```sh
curl -H 'Host: test.lab.example' http://<proxy-ip>/
curl --resolve test.lab.example:80:<proxy-ip> http://test.lab.example/
```
