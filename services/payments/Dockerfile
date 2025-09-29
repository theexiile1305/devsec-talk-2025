FROM golang:1.22-alpine AS build
WORKDIR /src
COPY go.mod ./
RUN go mod download
COPY . .
RUN CGO_ENABLED=0 go build -o /out/payments .

FROM gcr.io/distroless/static:nonroot
COPY --from=build /out/payments /payments
USER nonroot
EXPOSE 8080
ENTRYPOINT ["/payments"]
