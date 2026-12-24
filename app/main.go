// goserver: app de estudo para demonstrar ConfigMap, Secret e probes no Kubernetes.
package main

import (
	"fmt"
	"log"
	"net/http"
	"os"
	"time"
)

// startedAt marca a subida do processo: /healthz responde 500 nos primeiros
// 10s, simulando uma aplicação lenta para demonstrar startupProbe e readinessProbe.
var startedAt = time.Now()

// É var, e não const, para os testes poderem apontar para outro arquivo.
var familyFile = "/go/myfamily/family.txt"

func main() {
	mux := http.NewServeMux()
	mux.HandleFunc("/healthz", healthz)
	mux.HandleFunc("/secret", secret)
	mux.HandleFunc("/configmap", configMap)
	mux.HandleFunc("/", hello)

	addr := ":8000"
	log.Printf("goserver ouvindo em %s", addr)
	srv := &http.Server{Addr: addr, Handler: mux, ReadHeaderTimeout: 5 * time.Second}
	log.Fatal(srv.ListenAndServe())
}

// hello lê variáveis vindas do ConfigMap goserver-env (envFrom).
func hello(w http.ResponseWriter, _ *http.Request) {
	fmt.Fprintf(w, "Hello, I'm %s. I'm %s.", os.Getenv("NAME"), os.Getenv("AGE"))
}

// secret mostra valores vindos do Secret goserver-secret.
// Só para estudo: nunca exponha segredos numa API de verdade.
func secret(w http.ResponseWriter, _ *http.Request) {
	fmt.Fprintf(w, "User: %s. Password: %s", os.Getenv("USERNAME"), os.Getenv("PASSWORD"))
}

// configMap lê o arquivo montado a partir do ConfigMap configmap-family.
func configMap(w http.ResponseWriter, _ *http.Request) {
	data, err := os.ReadFile(familyFile)
	if err != nil {
		http.Error(w, "não consegui ler "+familyFile+": "+err.Error(), http.StatusInternalServerError)
		return
	}
	fmt.Fprintf(w, "My Family: %s.", string(data))
}

func healthz(w http.ResponseWriter, _ *http.Request) {
	duration := time.Since(startedAt)
	if duration < 10*time.Second {
		w.WriteHeader(http.StatusInternalServerError)
		fmt.Fprintf(w, "Duration: %.1fs", duration.Seconds())
		return
	}
	_, _ = w.Write([]byte("ok"))
}
