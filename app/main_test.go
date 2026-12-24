package main

import (
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"testing"
	"time"
)

// chama executa o handler e devolve o status e o corpo da resposta.
func chama(h http.HandlerFunc) (int, string) {
	rec := httptest.NewRecorder()
	h(rec, httptest.NewRequest(http.MethodGet, "/", nil))
	return rec.Code, rec.Body.String()
}

func confere(t *testing.T, h http.HandlerFunc, status int, corpo string) {
	t.Helper()
	gotStatus, gotCorpo := chama(h)
	if gotStatus != status || gotCorpo != corpo {
		t.Errorf("recebi %d %q, esperava %d %q", gotStatus, gotCorpo, status, corpo)
	}
}

func TestHello(t *testing.T) {
	t.Setenv("NAME", "Ana")
	t.Setenv("AGE", "30")
	confere(t, hello, http.StatusOK, "Hello, I'm Ana. I'm 30.")
}

func TestSecret(t *testing.T) {
	t.Setenv("USERNAME", "ana")
	t.Setenv("PASSWORD", "exemplo")
	confere(t, secret, http.StatusOK, "User: ana. Password: exemplo")
}

func TestConfigMap(t *testing.T) {
	original := familyFile
	t.Cleanup(func() { familyFile = original })

	familyFile = filepath.Join(t.TempDir(), "family.txt")
	if status, _ := chama(configMap); status != http.StatusInternalServerError {
		t.Errorf("sem o arquivo: recebi %d, esperava 500", status)
	}

	if err := os.WriteFile(familyFile, []byte("Ana, Beto"), 0o600); err != nil {
		t.Fatal(err)
	}
	confere(t, configMap, http.StatusOK, "My Family: Ana, Beto.")
}

func TestHealthz(t *testing.T) {
	original := startedAt
	t.Cleanup(func() { startedAt = original })

	startedAt = time.Now()
	if status, _ := chama(healthz); status != http.StatusInternalServerError {
		t.Errorf("logo após subir: recebi %d, esperava 500", status)
	}

	startedAt = time.Now().Add(-11 * time.Second)
	confere(t, healthz, http.StatusOK, "ok")
}
