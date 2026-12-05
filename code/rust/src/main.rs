//! Thin CLI of the BWRE/1 Rust port.
use std::fs;
use std::process::ExitCode;

use bwre::{canonical, parse_events, parse_scene, Event};

fn main() -> ExitCode {
    let args: Vec<String> = std::env::args().skip(1).collect();
    let mut scene_path: Option<String> = None;
    let mut events_path: Option<String> = None;
    let mut lang = "rust".to_string();
    let mut i = 0;
    while i < args.len() {
        match args[i].as_str() {
            "--scene" => {
                if i + 1 < args.len() {
                    i += 1;
                    scene_path = Some(args[i].clone());
                }
            }
            "--events" => {
                if i + 1 < args.len() {
                    i += 1;
                    events_path = Some(args[i].clone());
                }
            }
            "--lang" => {
                if i + 1 < args.len() {
                    i += 1;
                    lang = args[i].clone();
                }
            }
            _ => {}
        }
        i += 1;
    }
    let scene_path = match scene_path {
        Some(p) => p,
        None => {
            eprintln!("usage: bwre --scene <path.scene> [--events <path.events>] [--lang <id>]");
            return ExitCode::from(2);
        }
    };
    let text = match fs::read_to_string(&scene_path) {
        Ok(t) => t,
        Err(e) => {
            eprintln!("{}: {}", scene_path, e);
            return ExitCode::from(1);
        }
    };
    let sc = parse_scene(&text);
    let events: Vec<Event> = match events_path {
        Some(p) => match fs::read_to_string(&p) {
            Ok(t) => parse_events(&t),
            Err(e) => {
                eprintln!("{}: {}", p, e);
                return ExitCode::from(1);
            }
        },
        None => Vec::new(),
    };
    print!("{}", canonical(&sc, &events, &lang));
    ExitCode::SUCCESS
}
