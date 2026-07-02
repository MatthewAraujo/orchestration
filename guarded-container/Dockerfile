FROM node:24-bookworm-slim

ARG CODEX_NPM_VERSION=0.121.0

RUN apt-get update \
  && apt-get install -y --no-install-recommends bash git ca-certificates rsync \
  && rm -rf /var/lib/apt/lists/*

RUN npm install -g "@openai/codex@${CODEX_NPM_VERSION}"

COPY entrypoint.sh /usr/local/bin/guarded-task-loop-container
RUN chmod +x /usr/local/bin/guarded-task-loop-container

WORKDIR /workspace/repo
USER node
ENTRYPOINT ["/usr/local/bin/guarded-task-loop-container"]
