import std;
import json;
import src.version;

let OWNER_RULE = "lowercase letters, digits, - and _";
let NAME_RULE = "a lowercase letter, then lowercase letters, digits and _";
let REPO_RULE = "lowercase letters, digits, -, _ and .";
let GITHUB = "github.com/";

let KEYWORDS: const u8[:][46] = [
    "import", "namespace", "struct", "enum", "type", "fn", "thread_fn", "export", "simd",
    "recursive", "let", "var", "extern", "const", "pad", "reusable", "if", "else", "while",
    "for", "in", "loop", "block", "guard", "defer", "match", "return", "break", "continue",
    "as", "true", "false", "null", "self", "bool", "varint",
    "i8", "i16", "i32", "i64", "u8", "u16", "u32", "u64", "f32", "f64",
];

fn is_keyword(s: const u8[:]) -> bool { contains(KEYWORDS[..], s) }

fn valid_owner(s: const u8[:]) -> bool {
    guard s.len > 0 && s.len <= 64 && s[0] != '-' && s[0] != '_' else { return false; }
    for c in s {
        guard (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '-' || c == '_' else { return false; }
    }
    return true;
}

fn valid_name(s: const u8[:]) -> bool {
    guard s.len > 0 && s.len <= 64 && s[0] >= 'a' && s[0] <= 'z' else { return false; }
    for c in s {
        guard (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '_' else { return false; }
    }
    return !is_keyword(s);
}

fn name_problem(name: const u8[:]) -> u8[>..] {
    guard !is_keyword(name) else { return str("'", name, "' is a keyword in Goose"); }
    return str("use ", NAME_RULE, name_hint(name));
}

fn valid_repo_part(s: const u8[:]) -> bool {
    guard s.len > 0 && s.len <= 100 && s[0] != '.' && s[0] != '-' else { return false; }
    for c in s {
        let allowed = (c >= 'a' && c <= 'z') || (c >= '0' && c <= '9') || c == '-' || c == '_' || c == '.';
        guard allowed else { return false; }
    }
    return true;
}

fn valid_host(s: const u8[:]) -> bool { find(s, ".") > 0 && valid_repo_part(s) }

fn last_slash(s: const u8[:]) -> i64 {
    var i = s.len - 1;
    while i >= 0 && s[i] != '/' { i--; }
    return i;
}

fn repo_name(repo: const u8[:]) -> const u8[:] { repo[last_slash(repo) + 1..] }

fn has_host(repo: const u8[:]) -> bool {
    let slash = find(repo, "/");
    return slash > 0 && find(repo[..slash], ".") >= 0;
}

fn without_github(repo: const u8[:]) -> const u8[:] {
    if starts_with(repo, GITHUB) { return repo[GITHUB.len..]; }
    return repo;
}

fn repo_hint(name: const u8[:]) -> u8[>..] {
    var lower = str(name);
    to_lower(lower);
    guard lower != name && valid_repo_part(lower) else { return str(""); }
    return str("; say '", lower, "'");
}

fn repo_problem(repo: const u8[:]) -> u8[>..] {
    let parts = split(repo, '/');
    guard parts.len == 2 || parts.len == 3 else {
        return str("bad repository '", repo, "': expected owner/repo or host/owner/repo");
    }
    guard parts.len == 2 || valid_host(parts[0]) else { return str("bad host in '", repo, "'"); }
    guard valid_owner(parts[parts.len - 2]) else { return str("bad owner in '", repo, "': use ", OWNER_RULE); }
    let name = parts[parts.len - 1];
    guard valid_repo_part(name) else {
        return str("bad repository name in '", repo, "': use ", REPO_RULE, repo_hint(name));
    }
    return str("");
}

var warned_owner_text: u8[>..] = [];
var warned_owners: (const u8[:])[>..] = [];

fn has_upper(s: const u8[:]) -> bool {
    for c in s { if c >= 'A' && c <= 'Z' { return true; } }
    return false;
}

fn warn_once_about_owner(given: const u8[:], lowered: const u8[:]) {
    guard !contains(warned_owners[..], given) else { return; }
    let start = warned_owner_text.len;
    warned_owner_text.append(given);
    warned_owners.push(warned_owner_text[start..]);
    write_stderr(str("warning: owner '", given, "' is not lowercase: using '", lowered, "'\n"));
}

fn lowercase_owner(s: const u8[:], owner_length: i64, out: u8[>..]&) -> const u8[:] {
    guard has_upper(s[..owner_length]) else { return s; }
    let start = out.len;
    out.append(s);
    to_lower(out[start..start + owner_length]);
    let lowered = out[start..];
    warn_once_about_owner(s[..owner_length], lowered[..owner_length]);
    return lowered;
}

fn lowercase_spec_owner(spec: const u8[:], out: u8[>..]&) -> const u8[:] {
    let slash = find(spec, "/");
    guard slash >= 0 else { return spec; }
    return lowercase_owner(spec, slash, out);
}

fn normal_repo(s: const u8[:], out: u8[>..]&) -> const u8[:] {
    let given = without_github(s);
    let slash = last_slash(given);
    guard slash > 0 else { return given; }
    return lowercase_owner(given, slash, out);
}

fn name_suggestion(name: const u8[:]) -> u8[>..] {
    var suggestion: u8[>..] = [];
    for c in name { suggestion.push(if c == '-' { '_' } else if c >= 'A' && c <= 'Z' { c + 32 } else { c }); }
    return suggestion;
}

fn name_hint(name: const u8[:]) -> u8[>..] {
    let suggestion = name_suggestion(name);
    guard valid_name(suggestion) else { return str(""); }
    return str("; say '", suggestion, "'");
}

fn is_relative_path(path: const u8[:]) -> bool {
    path.len > 0 && path[0] != '/' && find(path, "\\") < 0 && find(path, ":") < 0 && find(path, "\"") < 0
}

fn valid_root_file(path: const u8[:]) -> bool {
    is_relative_path(path) && ends_with(path, ".goose") && path.len > 6 && find(path, "..") < 0
}

fn valid_inner_path(path: const u8[:]) -> bool {
    is_relative_path(path) && find(path, "..") < 0 && !starts_with(path, "./") && !ends_with(path, "/")
}


fn is_folder_path(text: const u8[:]) -> bool { starts_with(text, "./") || starts_with(text, "../") }

struct Dependency { name: const u8[:], version: Version }

fn format(out: u8[>..]&, d: Dependency) { format(out, d.name, ":", d.version); }

struct Override { name: const u8[:], version: Version, path: const u8[:] }

fn is_local(o: Override) -> bool { o.path.len > 0 }

struct Manifest {
    egg: Dependency, owner: const u8[:], name: const u8[:], repo: const u8[:], main: const u8[:], test: const u8[:],
    source: const u8[:], remote_first: bool, first_dependency: i64,
    dependency_count: i64, first_override: i64, override_count: i64, first_exclude: i64, exclude_count: i64,
}

fn dependencies_end(m: Manifest) -> i64 { m.first_dependency + m.dependency_count }
fn overrides_end(m: Manifest) -> i64 { m.first_override + m.override_count }
fn source_of(m: Manifest) -> const u8[:] { if m.source.len > 0 { m.source } else { "." } }

fn line_at(text: const u8[:], at: i64) -> i64 {
    var line = 1;
    for c in text[..min(at, text.len)] { if c == '\n' { line++; } }
    return line;
}

fn parse_manifest(src: const u8[:], dependencies: Dependency[>..]&, overrides: Override[>..]&,
                  excludes: (const u8[:])[>..]&, names: u8[>..]&) -> Manifest, u8[>..] {
    var r = json::reader(src);
    var m = Manifest { first_dependency: dependencies.len, first_override: overrides.len, first_exclude: excludes.len,
                       .. };
    var keys: (const u8[:])[>..] = [];
    var given_owner: const u8[:] = names[..0];
    var given_name: const u8[:] = names[..0];
    var has_version = false;
    var at = 0;

    fn fail(what: const u8[:]) {
        return Manifest {..}, str("line ", line_at(src, at), ": ", what) from parse_manifest;
    }

    fn fail_json() {
        at = r.error_at;
        fail(str(r.error, " (barn.json is strict JSON: no comments, no trailing commas)"));
    }

    fn check_json() {
        guard r.error.len == 0 else { fail_json(); }
    }

    fn keep(s: const u8[:]) -> const u8[:] {
        let start = names.len;
        names.append(s);
        return names[start..];
    }

    fn read_text(what: const u8[:]) -> const u8[:] {
        check_json();
        guard json::peek(r) == '"' else { fail(str(what, " must be a string")); }
        var scratch: u8[>..] = [];
        let value = json::read_string(r, scratch);
        check_json();
        return keep(value);
    }

    fn read_object<F>(k: const u8[:]) {
        check_json();
        guard json::peek(r) == '{' else { fail(str(k, " must be an object")); }
        json::each_member(r) { key =>
            check_json();
            at = r.pos;
            F(keep(key));
        };
        check_json();
    }

    fn read_array<F>(k: const u8[:]) {
        check_json();
        guard json::peek(r) == '[' else { fail(str(k, " must be an array")); }
        json::each_element(r) {
            check_json();
            at = r.pos;
            F();
        };
        check_json();
    }

    fn take_source() {
        let path = read_text("source");
        guard path == "." || valid_inner_path(path) else { fail(str("bad source '", path, "'")); }
        m.source = path;
    }

    fn take_excludes() {
        read_array("exclude") {
            let path = read_text("each exclude");
            guard valid_inner_path(path) else { fail(str("bad exclude '", path, "'")); }
            excludes.push(path);
        };
    }

    fn read_version(s: const u8[:]) -> Version {
        guard find(s, "->") < 0 else { fail(str("'", s, "': ranges are not supported")); }
        let v, ok = parse_version(s);
        guard ok else { fail(str("bad version '", s, "'")); }
        return v;
    }

    fn repo_key(s: const u8[:]) -> const u8[:] {
        let repo = normal_repo(s, names);
        let problem = repo_problem(repo);
        guard problem.len == 0 else { fail(problem); }
        return repo;
    }

    fn read_root_file(k: const u8[:]) -> const u8[:] {
        let path = read_text(k);
        guard valid_root_file(path) else { fail(str("bad ", k, " '", path, "'")); }
        return path;
    }

    fn take_dependencies() {
        read_object("dependencies") { key =>
            let name = repo_key(key);
            let d = Dependency { name: name, version: read_version(read_text(str("the version of ", name))) };
            for i in m.first_dependency..dependencies.len {
                guard dependencies[i].name != d.name else { fail(str(d.name, " is in dependencies twice")); }
            }
            dependencies.push(d);
        };
    }

    fn parse_override(name: const u8[:], value: const u8[:]) -> Override {
        let bad = str("bad override '", value, "': use a version, or a folder starting with ./ or ../");
        guard is_folder_path(value) else {
            guard find(value, "/") < 0 && find(value, "\\") < 0 else { fail(bad); }
            return Override { name: name, version: read_version(value), path: value[..0] };
        }
        guard is_relative_path(value) else { fail(bad); }
        return Override { name: name, path: value, .. };
    }

    fn take_overrides() {
        read_object("overrides") { key =>
            let name = repo_key(key);
            let o = parse_override(name, read_text(str("the override of ", name)));
            for i in m.first_override..overrides.len {
                guard overrides[i].name != o.name else { fail(str(o.name, " is in overrides twice")); }
            }
            overrides.push(o);
        };
    }

    fn take_value(k: const u8[:]) {
        if k == "owner" {
            given_owner = read_text(k);
            var owner = str(given_owner);
            to_lower(owner);
            guard valid_owner(owner) else { fail(str("bad owner: use ", OWNER_RULE)); }
        } else if k == "name" {
            given_name = read_text(k);
            guard valid_name(given_name) else { fail(str("bad name: ", name_problem(given_name))); }
        } else if k == "repo" {
            m.repo = repo_key(read_text(k));
        } else if k == "version" {
            m.egg.version = read_version(read_text(k));
            has_version = true;
            guard is_release(m.egg.version) else { fail("version must be x.y.z"); }
        } else if k == "main" {
            m.main = read_root_file(k);
        } else if k == "test" {
            m.test = read_root_file(k);
        } else if k == "local_priority" {
            check_json();
            let c = json::peek(r);
            guard c == 't' || c == 'f' else { fail("local_priority must be true or false"); }
            m.remote_first = !json::read_bool(r);
            check_json();
        } else if k == "source" {
            take_source();
        } else if k == "exclude" {
            take_excludes();
        } else if k == "dependencies" {
            take_dependencies();
        } else if k == "overrides" {
            take_overrides();
        } else {
            fail(str("unknown key '", k, "'"));
        }
    }

    guard json::peek(r) == '{' else { fail("expected a JSON object"); }
    read_object("barn.json") { k =>
        guard !contains(keys[..], k) else { fail(str(k, " is given twice")); }
        keys.push(k);
        take_value(k);
    };
    guard json::finish(r) else { fail_json(); }
    guard given_owner.len > 0 else { return Manifest {..}, str("missing \"owner\""); }
    guard given_name.len > 0 else { return Manifest {..}, str("missing \"name\""); }
    guard has_version else { return Manifest {..}, str("missing \"version\""); }
    m.owner = lowercase_owner(given_owner, given_owner.len, names);
    m.name = given_name;
    let start = names.len;
    format(names, m.owner, "/", given_name);
    m.egg.name = if m.repo.len > 0 { m.repo } else { names[start..] };
    m.dependency_count = dependencies.len - m.first_dependency;
    m.override_count = overrides.len - m.first_override;
    m.exclude_count = excludes.len - m.first_exclude;
    return m, str("");
}
