# Pinned by digest (17.0.21.1); Dependabot proposes updates
FROM amazoncorretto:17-alpine@sha256:45f029c659c0205534dee537231ba394daaea0b14ecbad59b55af9135a2c5211

# Install Nginx and process utilities
RUN apk add --no-cache nginx su-exec && \
    adduser -S -H -s /sbin/nologin app && \
    mkdir -p /run/nginx /var/lib/nginx/tmp && \
    chown -R nginx:nginx /var/lib/nginx /run/nginx

# Forward Nginx access and error logs directly to the Docker collector
RUN ln -sf /dev/stdout /var/log/nginx/access.log && \
    ln -sf /dev/stderr /var/log/nginx/error.log

WORKDIR /app
RUN chown app /app

# Copy the compiled JARs from the flat root directory populated by GitHub Actions
COPY app1.jar /app/app1.jar
COPY app2.jar /app/app2.jar

# Delete default Nginx server configs to prevent route conflicts
RUN rm -f /etc/nginx/http.d/default.conf /etc/nginx/conf.d/default.conf

# Inject the reverse proxy routing layout
COPY nginx.conf /etc/nginx/http.d/default.conf

# Setup the process startup script
COPY entrypoint.sh /app/entrypoint.sh
RUN chmod +x /app/entrypoint.sh

EXPOSE 80

# Fails when nginx or the game is not answering through the proxy
HEALTHCHECK --interval=30s --timeout=5s --start-period=60s --retries=3 \
    CMD wget -q -O /dev/null http://127.0.0.1/ || exit 1

ENTRYPOINT ["/app/entrypoint.sh"]
