# 0G RPC Node - Docker Setup (Testnet Galileo)

A Docker-based setup for running a 0G Chain RPC node on the Galileo testnet.

## Hardware Requirements

| Component | Requirement |
|-----------|-------------|
| Memory    | 64 GB       |
| CPU       | 8 cores     |
| Disk      | 4 TB NVME SSD |
| Bandwidth | 100 MBps up/down |

## Quick Start

### 1. Build and Run

```bash
# Build the Docker image
docker-compose build

# Start the node
docker-compose up -d

# View logs
docker-compose logs -f
```

### 2. Check Node Status

```bash
# Check sync status
curl http://localhost:26657/status | jq '.result.sync_info'

# Check connected peers
curl http://localhost:26657/net_info | jq '.result.n_peers'

# Check latest block
curl http://localhost:26657/status | jq '.result.sync_info.latest_block_height'
```

## Configuration

### Environment Variables

Edit `docker-compose.yml` to configure:

| Variable | Description | Default |
|----------|-------------|---------|
| `MONIKER` | Node name | `my-0g-rpc-node` |
| `EXTERNAL_ADDRESS` | Your public IP for P2P | - |
| `PERSISTENT_PEERS` | Comma-separated peer list | - |
| `SEEDS` | Comma-separated seed nodes | - |

### Adding Peers

Uncomment and configure in `docker-compose.yml`:

```yaml
environment:
  - PERSISTENT_PEERS=node_id@ip:port,node_id2@ip2:port
  - SEEDS=seed_node_id@ip:port
```

## Exposed Ports

| Port | Service | Description |
|------|---------|-------------|
| 8545 | Geth HTTP | JSON-RPC HTTP endpoint |
| 8546 | Geth WS | JSON-RPC WebSocket endpoint |
| 30303 | Geth P2P | Execution layer P2P |
| 26656 | 0gchaind P2P | Consensus layer P2P |
| 26657 | 0gchaind RPC | Tendermint RPC |
| 1317 | REST API | Cosmos REST API |
| 9090 | gRPC | gRPC endpoint |
| 9091 | gRPC Web | gRPC Web endpoint |

## RPC Endpoints

Once synced, use these endpoints:

```bash
# Tendermint RPC
http://localhost:26657

# REST API
http://localhost:1317

# gRPC
localhost:9090

# Geth JSON-RPC
http://localhost:8545

# Geth WebSocket
ws://localhost:8546
```

## Data Management

### Backup

```bash
# Stop the node
docker-compose down

# Backup data volume
docker run --rm -v 0g-data:/data -v $(pwd)/backup:/backup \
  ubuntu tar cvf /backup/0g-backup.tar /data
```

### Restore

```bash
# Restore from backup
docker run --rm -v 0g-data:/data -v $(pwd)/backup:/backup \
  ubuntu tar xvf /backup/0g-backup.tar -C /
```

## Troubleshooting

### View Logs

```bash
# All logs
docker-compose logs -f

# Geth logs only
docker exec 0g-rpc-galileo tail -f /var/log/geth.out.log

# 0gchaind logs only
docker exec 0g-rpc-galileo tail -f /var/log/0gchaind.out.log
```

### Restart Services

```bash
# Restart entire container
docker-compose restart

# Restart just the node
docker-compose down && docker-compose up -d
```

### Reset Data

```bash
# Stop and remove everything including data
docker-compose down -v

# Rebuild and start fresh
docker-compose up -d --build
```

## Network Information

- **Network**: Galileo (Testnet)
- **Chain ID**: `zgtendermint_16602-1`
- **Network ID**: `16602`

## License

MIT
