# Entorno de desarrollo del procedimiento de ISR: NASM + binutils + Python + PHP (FFI)
FROM ubuntu:24.04
RUN apt-get update \
 && apt-get install -y --no-install-recommends nasm binutils make python3 php-cli \
 && rm -rf /var/lib/apt/lists/*
WORKDIR /src
COPY . .
# Si una prueba falla, la imagen no se construye
RUN make test
# Por omision calcula el ISR mensual de las bases de ejemplo
CMD ["sh", "-c", "./isr < datos/bases.txt"]
