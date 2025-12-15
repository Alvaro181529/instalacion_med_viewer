#!/bin/bash
set -e

echo "===== INSTALACIÓN MED VIEWER ====="

# -------- VARIABLES --------
PROJECT_DIR="$HOME/medi-viewer-custom"
NODE_VERSION="20"
MONGO_DB="ohif-db"

# -------- FUNCIONES --------
check_install() {
  if dpkg -s "$1" &>/dev/null; then
    echo "✔ $1 ya está instalado"
    return 0
  else
    return 1
  fi
}

command_exists() {
  command -v "$1" &>/dev/null
}

# -------- ACTUALIZAR SISTEMA --------
echo "Actualizando sistema..."
sudo apt update -y
sudo apt upgrade -y

# -------- PAQUETES BASE --------
BASE_PKGS=(wget git curl lsb-release npm nginx)
for pkg in "${BASE_PKGS[@]}"; do
  if ! check_install "$pkg"; then
    sudo apt install -y "$pkg"
  fi
done

# -------- NODE.JS --------
if ! command_exists node || [[ "$(node -v)" != v${NODE_VERSION}* ]]; then
  echo "Instalando Node.js ${NODE_VERSION}..."
  curl -fsSL https://deb.nodesource.com/setup_${NODE_VERSION}.x | sudo -E bash -
  sudo apt install -y nodejs
else
  echo "✔ Node.js ya instalado"
fi

# -------- YARN / PM2 / SERVE --------
if ! command_exists yarn; then
  sudo npm install -g yarn@1.22.22
else
  echo "✔ Yarn ya instalado"
fi

if ! command_exists pm2; then
  sudo npm install -g pm2 serve puppeteer
else
  echo "✔ PM2 ya instalado"
fi

# -------- MONGODB --------
if ! command_exists mongod; then
  echo "Instalando MongoDB..."
  curl -fsSL https://pgp.mongodb.com/server-7.0.asc | sudo gpg --dearmor -o /usr/share/keyrings/mongodb.gpg
  echo "deb [ signed-by=/usr/share/keyrings/mongodb.gpg ] https://repo.mongodb.org/apt/ubuntu jammy/mongodb-org/7.0 multiverse" \
    | sudo tee /etc/apt/sources.list.d/mongodb-org-7.0.list
  sudo apt update
  sudo apt install -y mongodb-org
else
  echo "✔ MongoDB ya instalado"
fi

# -------- INICIAR MONGODB --------
sudo systemctl enable mongod
sudo systemctl start mongod

# -------- CREAR DB SI NO EXISTE --------
echo "Verificando base de datos MongoDB..."
mongosh <<EOF
use $MONGO_DB
db.log.insertOne({message:"Inicializado"})
EOF

# -------- NGINX --------
echo "Configurando NGINX..."
sudo tee /etc/nginx/sites-available/default > /dev/null <<EOF
server {
    listen 80;
    server_name _;
    location / {
        proxy_pass http://localhost:3000;
        proxy_set_header Host \$host;
    }
    location /api/ {
        proxy_pass http://localhost:5000;
        proxy_set_header Host \$host;
    }
}
EOF

sudo systemctl restart nginx

# -------- CLONAR PROYECTO --------
if [ ! -d "$PROJECT_DIR" ]; then
  git clone https://github.com/Medservice-sys/medi-viewer-custom.git "$PROJECT_DIR"
else
  echo "✔ Proyecto ya clonado"
fi

cd "$PROJECT_DIR"
git fetch
git checkout RIS_MEDVIEWER || git checkout -b sistema origin/RIS_MEDVIEWER

# -------- BACKEND --------
cd server
yarn install

if [ ! -f ".env" ]; then
  cp .env.example .env
  sed -i "s|MONGODB_URI=.*|MONGODB_URI=mongodb://localhost:27017/$MONGO_DB|" .env
fi

pm2 delete medi-server &>/dev/null || true
pm2 start "yarn start" --name medi-server

# -------- FRONTEND --------
cd "$PROJECT_DIR"
yarn install
yarn build

pm2 delete medi-viewer &>/dev/null || true
pm2 start "serve -s platform/app/dist -l 3000" --name medi-viewer

pm2 save

echo "===== MED VIEWER INSTALADO CORRECTAMENTE ====="
echo "Acceso: http://localhost"
