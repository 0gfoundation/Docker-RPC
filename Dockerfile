# 0G RPC Node - Testnet (Galileo)
# Non-validator node for RPC access

FROM --platform=linux/amd64 ubuntu:22.04

LABEL maintainer="0G RPC Node"
LABEL version="galileo-v3.0.3"
LABEL description="0G Chain Testnet RPC Node (Galileo)"

# Prevent interactive prompts during package installation
ENV DEBIAN_FRONTEND=noninteractive

# Install dependencies
RUN apt-get update && apt-get install -y \
    curl \
    wget \
    tar \
    jq \
    ca-certificates \
    supervisor \
    && rm -rf /var/lib/apt/lists/*

# Set environment variables
ENV NETWORK=galileo
ENV NETWORK_ID=16602
ENV DATA_PATH=/data
ENV GETH_HOME=${DATA_PATH}/geth-home
ENV CONSENSUS_HOME=${DATA_PATH}/0gchaind-home

# Create data directories
RUN mkdir -p ${DATA_PATH} ${GETH_HOME} ${CONSENSUS_HOME}

# Download and extract Galileo release
WORKDIR /opt/0g
RUN wget -q https://github.com/0gfoundation/0gchain-NG/releases/download/v3.0.3/galileo-v3.0.3.tar.gz \
    && tar -xzf galileo-v3.0.3.tar.gz \
    && mv galileo-v3.0.3/validator/bin/geth . \
    && mv galileo-v3.0.3/validator/bin/0gchaind . \
    && mv galileo-v3.0.3/validator/geth-genesis.json . \
    && mv galileo-v3.0.3/validator/geth-config.toml . \
    && mv galileo-v3.0.3/validator/kzg-trusted-setup.json . \
    && mv galileo-v3.0.3/validator/0g-home/0gchaind-home/config/genesis.json . \
    && rm -rf galileo-v3.0.3 galileo-v3.0.3.tar.gz \
    && chmod +x geth 0gchaind

# Add binaries to PATH
ENV PATH="/opt/0g:${PATH}"

# Copy configuration files
COPY entrypoint.sh /opt/0g/entrypoint.sh
COPY supervisord.conf /etc/supervisor/conf.d/supervisord.conf
RUN chmod +x /opt/0g/entrypoint.sh

# Expose ports
# Geth ports
EXPOSE 8545
EXPOSE 8546
EXPOSE 30303
EXPOSE 30303/udp

# 0gchaind ports
EXPOSE 26656
EXPOSE 26657
EXPOSE 26658
EXPOSE 1317
EXPOSE 9090
EXPOSE 9091

# Volume for persistent data
VOLUME ["/data"]

# Health check
HEALTHCHECK --interval=30s --timeout=10s --start-period=60s --retries=3 \
    CMD curl -sf http://localhost:26657/status || exit 1

ENTRYPOINT ["/opt/0g/entrypoint.sh"]
