#!/bin/sh
# Replays two sample alerts.
app="$HOME/Applications/HerdrNotch.app"
open -g -n "$app" --args post blocked "Claude Code" "herdr-notch" "" "Do you want to make this edit to main.swift?" demo-1
sleep 2
open -g -n "$app" --args post done "Codex" "lantern-app" "Fix login" "I fixed the login form validation and added two regression tests. All of them pass now." demo-2
