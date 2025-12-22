#!/bin/bash
set -e

DATA_PATH="/data"
OG_HOME="${DATA_PATH}/0g-home"
GETH_HOME="${OG_HOME}/geth-home"
CONSENSUS_HOME="${OG_HOME}/0gchaind-home"
LOG_DIR="${OG_HOME}/log"
MONIKER="${MONIKER:-0g-rpc-node}"

# Network configuration from Dockerfile ENV variables
# NETWORK: aristotle (mainnet) or galileo (testnet)
# NETWORK_ID: 16661 (mainnet) or 16602 (testnet)
# CHAIN_SPEC: mainnet or testnet
NETWORK="${NETWORK:-galileo}"
NETWORK_ID="${NETWORK_ID:-16602}"
CHAIN_SPEC="${CHAIN_SPEC:-testnet}"

# Display network info
if [ "$NETWORK" = "aristotle" ]; then
    NETWORK_DISPLAY="Mainnet (Aristotle)"
else
    NETWORK_DISPLAY="Testnet (Galileo)"
fi

echo "=========================================="
echo "  0G RPC Node - ${NETWORK_DISPLAY}"
echo "=========================================="
echo "[INFO] Network ID: ${NETWORK_ID}"
echo "[INFO] Chain Spec: ${CHAIN_SPEC}"

# Copy the pre-packaged 0g-home structure if not exists
if [ ! -d "${OG_HOME}" ]; then
    echo "[INFO] Copying 0g-home directory structure..."
    cp -r /opt/0g/0g-home ${DATA_PATH}/
    mkdir -p ${LOG_DIR}
    echo "[INFO] Directory structure created"
fi

# Initialize Geth if not already done
if [ ! -d "${GETH_HOME}/geth/chaindata" ]; then
    echo "[INFO] Initializing Geth execution client..."
    /opt/0g/geth init --datadir ${GETH_HOME} /opt/0g/geth-genesis.json
    echo "[INFO] Geth initialized successfully"
else
    echo "[INFO] Geth already initialized, skipping..."
fi

# Initialize 0gchaind if priv_validator_key.json doesn't exist
if [ ! -f "${CONSENSUS_HOME}/config/priv_validator_key.json" ]; then
    echo "[INFO] Initializing 0gchaind consensus client..."

    # Initialize to a temp directory with correct chain-spec
    /opt/0g/0gchaind init ${MONIKER} --home ${DATA_PATH}/tmp --chaincfg.chain-spec ${CHAIN_SPEC}

    # Copy the generated keys to the consensus home
    cp ${DATA_PATH}/tmp/data/priv_validator_state.json ${CONSENSUS_HOME}/data/
    cp ${DATA_PATH}/tmp/config/node_key.json ${CONSENSUS_HOME}/config/
    cp ${DATA_PATH}/tmp/config/priv_validator_key.json ${CONSENSUS_HOME}/config/

    # Clean up temp directory
    rm -rf ${DATA_PATH}/tmp

    echo "[INFO] 0gchaind initialized successfully"
else
    echo "[INFO] 0gchaind already initialized, skipping..."
fi

# Generate JWT token if not exists
if [ ! -f "${CONSENSUS_HOME}/config/jwt.hex" ]; then
    echo "[INFO] Generating JWT authentication token..."
    /opt/0g/0gchaind jwt generate --home ${CONSENSUS_HOME} --chaincfg.chain-spec ${CHAIN_SPEC}
    echo "[INFO] JWT token generated"
else
    echo "[INFO] JWT token already exists"
fi

# Copy JWT to multiple locations (processes may look in different places)
cp -f ${CONSENSUS_HOME}/config/jwt.hex /opt/0g/jwt.hex
cp -f ${CONSENSUS_HOME}/config/jwt.hex ${GETH_HOME}/jwt.hex
echo "[INFO] JWT file locations:"
ls -la /opt/0g/jwt.hex ${GETH_HOME}/jwt.hex ${CONSENSUS_HOME}/config/jwt.hex

# Update moniker in config.toml
sed -i "s/moniker = .*/moniker = \"${MONIKER}\"/" ${CONSENSUS_HOME}/config/config.toml

# Configure for RPC access - update config.toml
CONFIG_FILE="${CONSENSUS_HOME}/config/config.toml"
if [ -f "${CONFIG_FILE}" ]; then
    echo "[INFO] Configuring RPC settings..."

    # Enable RPC on all interfaces
    sed -i 's|laddr = "tcp://127.0.0.1:26657"|laddr = "tcp://0.0.0.0:26657"|' ${CONFIG_FILE}

    # Enable CORS
    sed -i 's/cors_allowed_origins = \[\]/cors_allowed_origins = ["*"]/' ${CONFIG_FILE}

    # Set external address if provided
    if [ -n "${EXTERNAL_ADDRESS}" ]; then
        sed -i "s|external_address = \"\"|external_address = \"${EXTERNAL_ADDRESS}:26656\"|" ${CONFIG_FILE}
    fi

    # Add persistent peers if provided
    if [ -n "${PERSISTENT_PEERS}" ]; then
        sed -i "s|persistent_peers = \"\"|persistent_peers = \"${PERSISTENT_PEERS}\"|" ${CONFIG_FILE}
    fi

    # Add seeds if provided
    if [ -n "${SEEDS}" ]; then
        sed -i "s|seeds = \"\"|seeds = \"${SEEDS}\"|" ${CONFIG_FILE}
    fi
fi

# Configure app.toml for API access
APP_CONFIG="${CONSENSUS_HOME}/config/app.toml"
if [ -f "${APP_CONFIG}" ]; then
    echo "[INFO] Configuring API settings..."
    sed -i 's/enable = false/enable = true/' ${APP_CONFIG}
    sed -i 's|address = "tcp://localhost:1317"|address = "tcp://0.0.0.0:1317"|' ${APP_CONFIG}
    sed -i 's|address = "localhost:9090"|address = "0.0.0.0:9090"|' ${APP_CONFIG}
fi

echo "[INFO] Configuration complete"

# Generate supervisord config with proper EXTERNAL_IP handling
SUPERVISORD_CONF="/etc/supervisor/conf.d/supervisord.conf"

# Build geth command (matching official docs exactly, using NETWORK_ID from Dockerfile)
GETH_CMD="/opt/0g/geth --config geth-config.toml --datadir /data/0g-home/geth-home --networkid ${NETWORK_ID}"
if [ -n "${EXTERNAL_IP}" ]; then
    GETH_CMD="${GETH_CMD} --nat extip:${EXTERNAL_IP}"
    echo "[INFO] Using external IP for geth NAT: ${EXTERNAL_IP}"
else
    echo "[WARN] EXTERNAL_IP not set, geth will use default NAT detection"
fi

echo "[DEBUG] Geth command: ${GETH_CMD}"

# Test geth binary and show version
echo "[DEBUG] Testing geth binary..."
/opt/0g/geth version || echo "[ERROR] geth version check failed"

# Show geth-config.toml contents for debugging
echo "[DEBUG] geth-config.toml contents:"
cat /opt/0g/geth-config.toml

# Quick test run of geth to catch startup errors
echo "[DEBUG] Running geth test to check for startup errors..."
cd /opt/0g
timeout 5 ${GETH_CMD} 2>&1 || true
echo "[DEBUG] Geth test complete (timeout is expected)"
cd /

# Build 0gchaind command
CHAIND_CMD="/opt/0g/0gchaind start --rpc.laddr tcp://0.0.0.0:26657 --chaincfg.kzg.trusted-setup-path=kzg-trusted-setup.json --chaincfg.engine.jwt-secret-path=jwt.hex --chaincfg.block-store-service.enabled --home /data/0g-home/0gchaind-home"
if [ -n "${EXTERNAL_IP}" ]; then
    CHAIND_CMD="${CHAIND_CMD} --p2p.external_address ${EXTERNAL_IP}:26656"
    echo "[INFO] Using external IP for 0gchaind P2P: ${EXTERNAL_IP}"
fi

# Write supervisord config
cat > ${SUPERVISORD_CONF} << EOF
[supervisord]
nodaemon=true
logfile=/var/log/supervisord.log
pidfile=/var/run/supervisord.pid
user=root

[program:geth]
command=${GETH_CMD}
directory=/opt/0g
autostart=true
autorestart=true
stderr_logfile=/data/0g-home/log/geth.err.log
stdout_logfile=/data/0g-home/log/geth.out.log
priority=10
startsecs=5

[program:0gchaind]
command=${CHAIND_CMD}
directory=/opt/0g
autostart=true
autorestart=true
stderr_logfile=/data/0g-home/log/0gchaind.err.log
stdout_logfile=/data/0g-home/log/0gchaind.out.log
priority=20
startsecs=10

[eventlistener:processes]
command=bash -c "echo READY && read line && kill -SIGTERM \$(cat /var/run/supervisord.pid)"
events=PROCESS_STATE_FATAL
EOF

echo "[INFO] Starting services via supervisord..."

# Start supervisord to manage both processes
exec /usr/bin/supervisord -c /etc/supervisor/conf.d/supervisord.conf
