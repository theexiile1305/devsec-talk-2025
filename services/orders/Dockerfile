FROM golang:1.22-alpine AS build
WORKDIR /src
COPY go.mod ./
RUN go mod download
COPY . .
RUN CGO_ENABLED=0 go build -o /out/orders .

FROM gcr.io/distroless/static:nonroot
COPY --from=build /out/orders /orders
USER nonroot
EXPOSE 8080
ENTRYPOINT ["/orders"]
