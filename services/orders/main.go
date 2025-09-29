package main

import (
	"bytes"
	"encoding/json"
	"fmt"
	"io"
	"log"
	"net/http"
	"os"
)

var (
	keycloakURL  = env("KEYCLOAK_URL", "http://keycloak.keycloak.svc.cluster.local:8080")
	realm        = env("REALM", "ztrust")
	clientID     = env("CLIENT_ID", "orders")
	clientSecret = os.Getenv("CLIENT_SECRET")
	paymentsURL  = env("PAYMENTS_URL", "http://payments.app.svc.cluster.local:8080")
)

func env(k, def string) string {
	if v := os.Getenv(k); v != "" {
		return v
	}
	return def
}

func main() {
	http.HandleFunc("/orders", func(w http.ResponseWriter, r *http.Request) {
		out := map[string]string{"status": "ok", "service": "orders"}
		writeJSON(w, 200, out)
	})
	http.HandleFunc("/call-payments", handleCallPayments)

	addr := ":8080"
	log.Printf("orders listening on %s", addr)
	log.Fatal(http.ListenAndServe(addr, nil))
}

func handleCallPayments(w http.ResponseWriter, r *http.Request) {
	auth := r.Header.Get("Authorization")
	if auth == "" {
		writeJSON(w, 401, map[string]string{"error": "missing Authorization"})
		return
	}
	userToken := auth[len("Bearer "):]

	// Token Exchange (RFC 8693)
	exchanged, err := exchangeToken(userToken, "payments")
	if err != nil {
		writeJSON(w, 502, map[string]string{"error": "exchange failed", "detail": err.Error()})
		return
	}

	req, _ := http.NewRequest("GET", paymentsURL+"/", nil)
	req.Header.Set("Authorization", "Bearer "+exchanged)
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		writeJSON(w, 502, map[string]string{"error": "call payments failed", "detail": err.Error()})
		return
	}
	defer resp.Body.Close()
	body, _ := io.ReadAll(resp.Body)
	w.WriteHeader(resp.StatusCode)
	w.Header().Set("Content-Type", "application/json")
	w.Write(body)
}

func exchangeToken(subjectToken, audience string) (string, error) {
	endpoint := fmt.Sprintf("%s/realms/%s/protocol/openid-connect/token", keycloakURL, realm)
	data := fmt.Sprintf(
		"grant_type=urn:ietf:params:oauth:grant-type:token-exchange&client_id=%s&client_secret=%s&subject_token=%s&subject_token_type=urn:ietf:params:oauth:token-type:access_token&requested_token_type=urn:ietf:params:oauth:token-type:access_token&audience=%s",
		clientID, clientSecret, subjectToken, audience,
	)
	req, _ := http.NewRequest("POST", endpoint, bytes.NewBufferString(data))
	req.Header.Set("Content-Type", "application/x-www-form-urlencoded")
	resp, err := http.DefaultClient.Do(req)
	if err != nil {
		return "", err
	}
	defer resp.Body.Close()
	if resp.StatusCode != 200 {
		b, _ := io.ReadAll(resp.Body)
		return "", fmt.Errorf("status %d: %s", resp.StatusCode, string(b))
	}
	var out struct {
		AccessToken string `json:"access_token"`
	}
	if err := json.NewDecoder(resp.Body).Decode(&out); err != nil {
		return "", err
	}
	return out.AccessToken, nil
}

func writeJSON(w http.ResponseWriter, code int, v any) {
	w.Header().Set("Content-Type", "application/json")
	w.WriteHeader(code)
	enc := json.NewEncoder(w)
	enc.SetEscapeHTML(false)
	_ = enc.Encode(v)
}
