FROM nickblah/lua:5.1-alpine

RUN apk add --no-cache luarocks5.1 lua5.1-dev gcc musl-dev \
    && luarocks-5.1 install luacheck \
    && luarocks-5.1 install busted \
    && apk del gcc musl-dev

WORKDIR /addon
