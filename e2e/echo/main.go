// echo: simple HTTP echo server that returns request headers as JSON.
// Used for e2e testing - verifies that filters actually modified headers.
package main

import (
	"encoding/json"
	"fmt"
	"net/http"
)

func main() {
	http.HandleFunc("/", func(w http.ResponseWriter, r *http.Request) {
		headers := map[string]string{}
		for k, vs := range r.Header {
			if len(vs) > 0 {
				headers[k] = vs[0]
			}
		}
		w.Header().Set("Content-Type", "application/json")
		json.NewEncoder(w).Encode(map[string]any{
			"method":  r.Method,
			"path":    r.URL.Path,
			"headers": headers,
		})
	})
	fmt.Println("echo listening on :9999")
	http.ListenAndServe(":9999", nil)
}
