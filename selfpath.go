package main

import (
	"os"
	"os/exec"
	"path/filepath"
)

// version is set at release time with -ldflags "-X main.version=vX.Y.Z".
var version = "dev"

// selfPath is the stable path to this program: the link on PATH (Homebrew's
// /opt/homebrew/bin/rex-activity, say) when it leads here, rather than the versioned
// file it points to, so a brew upgrade doesn't break hooks and configs that
// recorded it.
func selfPath() (string, error) {
	exe, err := os.Executable()
	if err != nil {
		return "", err
	}
	real, err := filepath.EvalSymlinks(exe)
	if err != nil {
		real = exe
	}
	if lp, err := exec.LookPath("rex-activity"); err == nil {
		if a, _ := filepath.EvalSymlinks(lp); a != "" && a == real {
			if abs, err := filepath.Abs(lp); err == nil {
				return abs, nil
			}
		}
	}
	return real, nil
}
