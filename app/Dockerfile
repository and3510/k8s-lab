# Build em duas etapas: compila com a imagem do Go e copia só o binário
# para uma imagem distroless (~10 MB, sem shell, roda como non-root).
FROM golang:1.24-alpine AS build
WORKDIR /src
COPY go.mod ./
COPY *.go ./
RUN CGO_ENABLED=0 go build -trimpath -ldflags="-s -w" -o /server .

FROM gcr.io/distroless/static-debian12:nonroot
COPY --from=build /server /server
EXPOSE 8000
USER nonroot:nonroot
ENTRYPOINT ["/server"]
