package main

import (
	"log"
	"net/http"
	"os"
	"time"

	"traveltrace/api/internal/router"
)

func main() {
	address := os.Getenv("API_ADDR")
	if address == "" {
		address = "127.0.0.1:8081"
	}
	server := &http.Server{
		Addr:              address,
		Handler:           router.New(),
		ReadHeaderTimeout: 5 * time.Second,
	}
	log.Printf("TravelTrace API listening on %s", address)
	if err := server.ListenAndServe(); err != nil && err != http.ErrServerClosed {
		log.Fatal(err)
	}
}
