#!/bin/bash
set -e

DATA_PATH="${DATA_PATH:-/data}"
GETH_HOME="${DATA_PATH}/geth-home"
CONSENSUS_HOME="${DATA_PATH}/0gchaind-home"
MONIKER="${MONIKER:-0g-rpc-node}"

echo "=========================================="
echo "  0G RPC Node - Testnet (Galileo)"
echo "=========================================="

# Initialize Geth if not already done
if [ ! -d "${GETH_HOME}/geth" ]; then
    echo "[INFO] Initializing Geth execution client..."
    geth init --datadir ${GETH_HOME} /opt/0g/geth-genesis.json
    echo "[INFO] Geth initialized successfully"
else
    echo "[INFO] Geth already initialized, skipping..."
fi

# Initialize 0gchaind if not already done
if [ ! -f "${CONSENSUS_HOME}/config/genesis.json" ]; then
    echo "[INFO] Initializing 0gchaind consensus client..."
    0gchaind init ${MONIKER} --home ${CONSENSUS_HOME} --chain-id zgtendermint_16602-1

    # Copy genesis and config files
    cp /opt/0g/genesis.json ${CONSENSUS_HOME}/config/genesis.json

    # Copy geth config if exists
    if [ -f "/opt/0g/geth-config.toml" ]; then
        cp /opt/0g/geth-config.toml ${GETH_HOME}/geth-config.toml
    fi

    echo "[INFO] 0gchaind initialized successfully"
else
    echo "[INFO] 0gchaind already initialized, skipping..."
fi

# Generate JWT token if not exists
JWT_FILE="${GETH_HOME}/jwt.hex"
if [ ! -f "${JWT_FILE}" ]; then
    echo "[INFO] Generating JWT authentication token..."
    echo -n "0x$(openssl rand -hex 32)" > ${JWT_FILE}
    echo "[INFO] JWT token generated"
else
    echo "[INFO] JWT token already exists"
fi

# Copy JWT to consensus home and working directory (0gchaind needs it in cwd)
cp ${JWT_FILE} ${CONSENSUS_HOME}/config/jwt.hex
cp ${JWT_FILE} /data/jwt.hex

# Configure for RPC access - update config.toml
CONFIG_FILE="${CONSENSUS_HOME}/config/config.toml"
if [ -f "${CONFIG_FILE}" ]; then
    echo "[INFO] Configuring RPC settings..."

    # Enable RPC and set to listen on all interfaces
    sed -i 's/laddr = "tcp:\/\/127.0.0.1:26657"/laddr = "tcp:\/\/0.0.0.0:26657"/' ${CONFIG_FILE}

    # Enable CORS for RPC
    sed -i 's/cors_allowed_origins = \[\]/cors_allowed_origins = ["*"]/' ${CONFIG_FILE}

    # Set external address if provided
    if [ -n "${EXTERNAL_ADDRESS}" ]; then
        sed -i "s/external_address = \"\"/external_address = \"${EXTERNAL_ADDRESS}:26656\"/" ${CONFIG_FILE}
    fi

    # Add persistent peers if provided
    if [ -n "${PERSISTENT_PEERS}" ]; then
        sed -i "s/persistent_peers = \"\"/persistent_peers = \"${PERSISTENT_PEERS}\"/" ${CONFIG_FILE}
    fi

    # Add seeds if provided
    if [ -n "${SEEDS}" ]; then
        sed -i "s/seeds = \"\"/seeds = \"${SEEDS}\"/" ${CONFIG_FILE}
    fi
fi

# Configure app.toml for API access
APP_CONFIG="${CONSENSUS_HOME}/config/app.toml"
if [ -f "${APP_CONFIG}" ]; then
    echo "[INFO] Configuring API settings..."

    # Enable API
    sed -i 's/enable = false/enable = true/' ${APP_CONFIG}
    sed -i 's/swagger = false/swagger = true/' ${APP_CONFIG}
    sed -i 's/address = "tcp:\/\/localhost:1317"/address = "tcp:\/\/0.0.0.0:1317"/' ${APP_CONFIG}

    # Enable gRPC
    sed -i 's/address = "localhost:9090"/address = "0.0.0.0:9090"/' ${APP_CONFIG}
fi

echo "[INFO] Configuration complete"
echo "[INFO] Starting services via supervisord..."

# Start supervisord to manage both processes
exec /usr/bin/supervisord -c /etc/supervisor/conf.d/supervisord.conf
