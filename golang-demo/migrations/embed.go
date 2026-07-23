// Package migrations embeds the SQL migration files into the binary so the
// server has no runtime dependency on the filesystem layout.
package migrations

import "embed"

//go:embed *.sql
var FS embed.FS
