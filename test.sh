#!/bin/bash
# 1. Configuration - EDIT THESE
LICENSE_KEY="eu01xx0660541c5c7beac5276283e887FFFFNRAL"
#"eu01xxd4d6c8966370e6da5139dc374fFFFFNRAL"
OTLP_ENDPOINT="otlp.eu01.nr-data.net" # Use otlp.eu.nr-data.net for EU region
OTEL_VERSION="0.147.0"
# 1b. get machine-id
MACHINE_ID=$(cat /etc/machine-id)

# 2. Detect Architecture (Pi 4 is typically aarch64 for 64-bit OS)
ARCH=$(uname -m)
if [ "$ARCH" = "aarch64" ]; then
    PKG_ARCH="arm64"
elif [ "$ARCH" = "armv7l" ]; then
    PKG_ARCH="armhf"
else
    echo "Unsupported architecture: $ARCH"; exit 1
fi

# 3. Download and Install .deb package
#echo "Downloading OTel Collector v$OTEL_VERSION for $PKG_ARCH..."
#FILE="otelcol-contrib_${OTEL_VERSION}_linux_${PKG_ARCH}.deb"
#wget "https://github.com{OTEL_VERSION}/${FILE}"
#sudo dpkg -i "$FILE"

# 4. Create the New Relic Configuration
echo "Applying New Relic configuration..."
cat <<EOF | sudo tee /etc/otelcol-contrib/config.yaml
receivers:
  otlp:
    protocols:
      grpc:
      http:
  hostmetrics:
    collection_interval: 10s
    scrapers:
      cpu:
      memory:
      network:
      disk:

processors:
  batch:
  resourcedetection:
    detectors: [system]
    system:
      hostname_sources: ["os"]
  resource:
    attributes:
      # 1. This maps it to the Infrastructure/Host UI
      - key: host.name
        value: "pi4-02"
        action: upsert
      # 2. This tells New Relic what 'type' of entity it is
      - key: newrelic.source
        value: "api.opentelemetry"
        action: upsert
      # 3. This makes it show up under 'Host' too
      - key: host.id
        value: "$MACHINE_ID"
        action: upsert

exporters:
  otlphttp:
    endpoint: "https://$OTLP_ENDPOINT"
    headers:
      api-key: "$LICENSE_KEY"
service:
  telemetry:
    logs:
      level: debug              # Sets the level of detail (debug, info, warn, error)
      encoding: json            # Formats logs as JSON for easier parsing (or 'console')
      output_paths:             # Redirects internal logs to a specific file
        - "stderr"              # Keep logging to console
        - "/var/log/otelcol/otelcol.log" # ALSO log to this specific file

  pipelines:
    metrics:
      receivers: [otlp, hostmetrics]
      processors: [resourcedetection, resource, batch]
      exporters: [otlphttp]
EOF

# 5. Restart and Enable Service
sudo systemctl daemon-reload
sudo systemctl enable otelcol-contrib
sudo systemctl restart otelcol-contrib



echo "Installation complete. Check logs with: sudo journalctl -u otelcol-contrib -f"
