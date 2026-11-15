// Command bwre is the thin CLI of the BWRE/1 Go port.
package main

import (
	"fmt"
	"os"

	bwre "bwre"
)

func main() {
	scenePath, eventsPath, lang := "", "", "go"
	args := os.Args[1:]
	for i := 0; i < len(args); i++ {
		switch args[i] {
		case "--scene":
			if i+1 < len(args) {
				i++
				scenePath = args[i]
			}
		case "--events":
			if i+1 < len(args) {
				i++
				eventsPath = args[i]
			}
		case "--lang":
			if i+1 < len(args) {
				i++
				lang = args[i]
			}
		}
	}
	if scenePath == "" {
		fmt.Fprintln(os.Stderr, "usage: bwre --scene <path.scene> [--events <path.events>] [--lang <id>]")
		os.Exit(2)
	}
	data, err := os.ReadFile(scenePath)
	if err != nil {
		fmt.Fprintln(os.Stderr, err)
		os.Exit(1)
	}
	var ev []bwre.Event
	if eventsPath != "" {
		edata, err := os.ReadFile(eventsPath)
		if err != nil {
			fmt.Fprintln(os.Stderr, err)
			os.Exit(1)
		}
		ev = bwre.ParseEvents(string(edata))
	}
	os.Stdout.WriteString(bwre.Canonical(bwre.ParseScene(string(data)), ev, lang))
}
