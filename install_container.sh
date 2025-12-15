#!/bin/bash
set -e

echo "===== INSTALACIÓN DCM4CHEE ====="

# -------- DOCKER --------
if ! command -v docker &>/dev/null; then
  sudo apt install -y docker.io
fi

sudo systemctl enable docker
sudo systemctl start docker

# -------- RED --------
docker network inspect dcm4chee_default &>/dev/null || \
docker network create dcm4chee_default

# -------- CONTENEDORES --------
run_container() {
  if docker ps -a --format '{{.Names}}' | grep -q "^$1$"; then
    echo "✔ Contenedor $1 ya existe"
  else
    eval "$2"
  fi
}

run_container ldap "docker run -d --network=dcm4chee_default --name ldap -p 389:389 dcm4che/slapd-dcm4chee:2.4.44-12.0"
run_container db "docker run -d --network=dcm4chee_default --name db -p 5432:5432 -e POSTGRES_DB=pacsdb -e POSTGRES_USER=pacs -e POSTGRES_PASSWORD=pacs dcm4che/postgres-dcm4chee:10.0-12"
run_container arc "docker run -d --network=dcm4chee_default --name arc -p 8080:8080 -p 11112:11112 -e POSTGRES_DB=pacsdb -e POSTGRES_USER=pacs -e POSTGRES_PASSWORD=pacs dcm4che/dcm4chee-arc-psql:5.12.0"
run_container oviyam "docker run -d --network=dcm4chee_default --name oviyam -p 80:8080 informaticamedica/oviyam:2.7.1"

echo "===== DCM4CHEE INSTALADO ====="
