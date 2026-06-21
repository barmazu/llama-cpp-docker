FROM nvidia/cuda:13.0.2-devel-ubuntu24.04 AS env-build

WORKDIR /srv

# install build tools and dependencies
RUN apt-get update && apt-get install -y make git cmake clang-20 libomp-20-dev \
  curl ca-certificates libssl-dev zlib1g-dev xz-utils

ARG CC=clang-20
ARG CXX=clang++-20

# clone and compile llama.cpp
ENV PKG_CONFIG_PATH=/usr/local/lib/pkgconfig
ENV LDFLAGS="-L/usr/local/lib -lssl -lcrypto -lz"

RUN git clone --verbose https://github.com/ggml-org/llama.cpp.git \
  && cd llama.cpp \
  && cmake -B build -DGGML_CUDA=on -DBUILD_SHARED_LIBS=off -DLLAMA_OPENSSL=on \
  && cmake --build build --config Release -j

FROM ubuntu:24.04 AS env-deploy

# install gosu to run as nonroot and ca-certificates to download models
RUN apt-get update && apt-get install -y gosu ca-certificates libnccl-dev \
  && rm -rf /var/lib/apt/lists/*

# copy openmp and cuda libraries
ENV LD_LIBRARY_PATH=/usr/local/lib:/usr/lib:/usr/lib64
COPY --from=0 /usr/lib/llvm-20/lib/libomp.so.5 /usr/local/lib/
COPY --from=0 /usr/local/cuda/lib64/libcublas.so.13 /usr/local/lib/
COPY --from=0 /usr/local/cuda/lib64/libcublasLt.so.13 /usr/local/lib/
COPY --from=0 /usr/local/cuda/lib64/libcudart.so.13 /usr/local/lib/
COPY --from=0 /usr/local/cuda-13.0/compat/libcuda.so.1 /usr/local/lib/
# copy llama.cpp binaries
COPY --from=0 /srv/llama.cpp/build/bin/llama-cli /usr/local/bin/
COPY --from=0 /srv/llama.cpp/build/bin/llama-server /usr/local/bin/

# create llama user and set home directory
RUN useradd --system --create-home llama

WORKDIR /home/llama

EXPOSE 8080

# copy and set entrypoint script
COPY docker-task /usr/local/bin/docker-task

ENTRYPOINT [ "/usr/local/bin/docker-task", "entrypoint" ]

