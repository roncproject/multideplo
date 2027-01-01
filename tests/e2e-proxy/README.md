# e2e-proxy

Behave + Playwright scenarios that test the Nginx routing in `nginx.conf`
against the real built container (not the bare jar).

## Run locally

```sh
# from the repo root: put the built game jar at ./app1.jar first
docker build -t multideplo .
docker run -d --name proxy-test -p 8080:80 multideplo

cd tests/e2e-proxy
pip install -r requirements.txt
python -m playwright install chromium
BASE_URL=http://localhost:8080 behave
```

`BASE_URL` defaults to `http://localhost:8080`, matching the `-p 8080:80`
mapping above (and CI). If you run the container on port 80 as in the root
README, use `BASE_URL=http://localhost behave`.

CI runs this suite in the `build` job of `deploy.yml`.
