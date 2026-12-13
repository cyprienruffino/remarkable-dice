// AppLoad backend for Dice & Life: keeps the frontend's state (players, life
// totals, recent rolls) saved, so a game survives closing the app, and reads
// and writes the match tracker's files (decks/<deck>/<match>.json) for it.

#include "appload.h"
#include "http_share.h"
#include "pen_strokes.h"
#include "share_page.h"

#include <algorithm>
#include <cerrno>
#include <cstdio>
#include <cstdlib>
#include <filesystem>
#include <fstream>
#include <iostream>
#include <sstream>
#include <vector>

#include <poll.h>

// Must match ui/main.qml
constexpr int MSG_SAVE = 1;   // frontend -> backend: state as JSON
// The match tracker's files, by path in the data folder (never outside it)
constexpr int MSG_LIBRARY = 2; // frontend -> backend: send every deck and its matches
constexpr int MSG_WRITE = 3;   // frontend -> backend: "path\ncontents"
constexpr int MSG_READ = 4;    // frontend -> backend: "path"
constexpr int MSG_MOVE = 5;    // frontend -> backend: "from\nto"
constexpr int MSG_REMOVE = 6;  // frontend -> backend: "path", into the trash folder
constexpr int MSG_MKDIR = 7;   // frontend -> backend: "path"
constexpr int MSG_SHARE = 8;   // frontend -> backend: "on" or "off", sharing the matches over Wi-Fi
constexpr int MSG_SHARING = 104; // backend -> frontend: {"on", "url"}
constexpr int MSG_DECKS = 102; // backend -> frontend: {"decks": [{"name", "matches": [{"file", "match": {…}}]}]}
constexpr int MSG_FILE = 103;  // backend -> frontend: "path\ncontents" ("" if none)
constexpr int MSG_STATE = 100; // backend -> frontend: saved state as JSON, "{}" if none
constexpr int MSG_STROKE = 101; // backend -> frontend: a pen stroke, {"eraser", "points": [x, y, ...]} in screen pixels

namespace {

std::filesystem::path dataDir()
{
    const char *home = std::getenv("HOME");
    return std::filesystem::path(home ? home : ".") / ".local/share/dice";
}

std::filesystem::path statePath()
{
    return dataDir() / "state.json";
}

// A path in the data folder, or empty if it would leave it
std::filesystem::path dataPath(const std::string &relative)
{
    const std::filesystem::path path = (dataDir() / relative).lexically_normal();
    const std::string root = dataDir().lexically_normal().string() + "/";
    return relative.empty() || path.string().rfind(root, 0) != 0 ? std::filesystem::path() : path;
}

std::string readFile(const std::filesystem::path &path)
{
    std::ifstream file(path);
    std::stringstream contents;
    contents << file.rdbuf();
    return file ? contents.str() : "";
}

// Written then renamed, so a crash can't leave a truncated file
bool writeFile(const std::filesystem::path &path, const std::string &contents)
{
    std::error_code error;
    std::filesystem::create_directories(path.parent_path(), error);
    const std::filesystem::path temporary = path.string() + ".new";
    {
        std::ofstream file(temporary);
        file << contents;
        if (!file) {
            std::cerr << "Failed to save " << temporary << std::endl;
            return false;
        }
    }
    std::filesystem::rename(temporary, path, error);
    return !error;
}

std::string jsonString(const std::string &text)
{
    std::string out = "\"";
    for (char c : text) {
        if (c == '"' || c == '\\') {
            out += '\\';
            out += c;
        } else if ((unsigned char)c < 0x20) {
            char escaped[8];
            std::snprintf(escaped, sizeof escaped, "\\u%04x", c);
            out += escaped;
        } else {
            out += c;
        }
    }
    return out + "\"";
}

// Every deck (a folder of decks/) and its matches' files, as written by the
// frontend, oldest first (notes are images beside them)
std::string library()
{
    namespace fs = std::filesystem;
    std::error_code error;
    std::vector<fs::path> decks;
    for (const fs::directory_entry &entry : fs::directory_iterator(dataDir() / "decks", error)) {
        if (entry.is_directory()) {
            decks.push_back(entry.path());
        }
    }
    std::sort(decks.begin(), decks.end());
    std::string json = "{\"decks\":[";
    for (size_t d = 0; d < decks.size(); d++) {
        std::vector<fs::path> matches;
        for (const fs::directory_entry &entry : fs::directory_iterator(decks[d], error)) {
            const std::string name = entry.path().filename().string();
            if (entry.is_regular_file() && name.ends_with(".json")) {
                matches.push_back(entry.path());
            }
        }
        std::sort(matches.begin(), matches.end());
        json += std::string(d ? "," : "") + "{\"name\":" + jsonString(decks[d].filename().string()) + ",\"matches\":[";
        bool first = true;
        for (const fs::path &match : matches) {
            const std::string contents = readFile(match);
            if (contents.find('{') == std::string::npos) {
                continue;
            }
            json += std::string(first ? "" : ",") + "{\"file\":" + jsonString(fs::relative(match, dataDir()).string())
                + ",\"match\":" + contents + "}";
            first = false;
        }
        json += "]}";
    }
    return json + "]}";
}

std::string load()
{
    std::ifstream file(statePath());
    std::stringstream contents;
    contents << file.rdbuf();
    return file && !contents.str().empty() ? contents.str() : "{}";
}

void save(const std::string &state)
{
    writeFile(statePath(), state);
}

// The Wi-Fi page's answers: the page, the library, a file, everything zipped
share::Server::Response answer(const std::string &path, const std::string &query)
{
    namespace fs = std::filesystem;
    if (path == "/" || path == "/index.html") {
        return { "200 OK", "text/html; charset=utf-8", SHARE_PAGE };
    }
    if (path == "/api/library") {
        return { "200 OK", "application/json", library() };
    }
    if (path.rfind("/file/", 0) == 0) {
        const fs::path file = dataPath(path.substr(6));
        if (file.empty() || !fs::is_regular_file(file) || file.filename() == "state.json") {
            return { "404 Not Found", "text/plain", "No such file" };
        }
        const std::string extension = file.extension().string();
        const std::string type = extension == ".json" ? "application/json; charset=utf-8"
            : extension == ".svg" ? "image/svg+xml" : extension == ".csv" ? "text/csv; charset=utf-8" : "application/octet-stream";
        return { "200 OK", type, readFile(file), query == "download" ? file.filename().string() : "" };
    }
    if (path == "/all.zip") {
        // The decks' files and matches.csv, as they are in the data folder
        share::Zip zip;
        std::error_code error;
        std::vector<fs::path> files;
        for (const fs::directory_entry &entry : fs::recursive_directory_iterator(dataDir() / "decks", error)) {
            if (entry.is_regular_file()) {
                files.push_back(entry.path());
            }
        }
        std::sort(files.begin(), files.end());
        if (fs::exists(dataDir() / "matches.csv")) {
            files.push_back(dataDir() / "matches.csv");
        }
        for (const fs::path &file : files) {
            zip.add("games/" + fs::relative(file, dataDir()).string(), readFile(file));
        }
        return { "200 OK", "application/zip", zip.finish(), "games.zip" };
    }
    return { "404 Not Found", "text/plain", "Not found" };
}

// "first\nsecond" split at its first newline
std::pair<std::string, std::string> splitLine(const std::string &text)
{
    const size_t at = text.find('\n');
    return at == std::string::npos ? std::make_pair(text, std::string()) : std::make_pair(text.substr(0, at), text.substr(at + 1));
}

std::string strokeJson(const rmpen::Stroke &stroke)
{
    std::ostringstream json;
    json.setf(std::ios::fixed);
    json.precision(1);
    json << "{\"eraser\":" << (stroke.eraser ? "true" : "false") << ",\"points\":[";
    for (size_t i = 0; i < stroke.points.size(); i++) {
        json << (i ? "," : "") << stroke.points[i].x << ',' << stroke.points[i].y;
    }
    json << "]}";
    return json.str();
}

} // namespace

int main(int argc, char *argv[])
{
    if (argc < 2) {
        std::cerr << "Usage: " << argv[0] << " <appload socket path>" << std::endl;
        return 1;
    }

    appload::Connection appload;
    if (!appload.connect(argv[1])) {
        perror("connect");
        return 1;
    }

    // Pen strokes for the notes page's native ink, which doesn't give them to the app
    rmpen::StrokeReader pen;
    pen.open();

    // Sharing the matches over Wi-Fi, while asked to
    share::Server server;

    appload::Message message;
    while (true) {
        pollfd fds[3] = { { appload.fd(), POLLIN, 0 }, { pen.fd(), POLLIN, 0 }, { server.fd(), POLLIN, 0 } };
        if (poll(fds, 3, -1) < 0) {
            if (errno == EINTR) {
                continue;
            }
            break;
        }
        if (pen.fd() != -1 && (fds[1].revents & POLLIN)) {
            pen.read([&](const rmpen::Stroke &stroke) { appload.send(MSG_STROKE, strokeJson(stroke)); });
        }
        if (server.fd() != -1 && (fds[2].revents & POLLIN)) {
            server.accept();
        }
        if (!(fds[0].revents & (POLLIN | POLLHUP | POLLERR))) {
            continue;
        }
        if (!appload.receive(&message)) {
            break;
        }
        switch (message.type) {
        case appload::MSG_TERMINATE:
            return 0;
        case appload::MSG_NEW_FRONTEND:
            appload.send(MSG_STATE, load());
            break;
        case MSG_SAVE:
            save(message.contents);
            break;
        case MSG_LIBRARY:
            appload.send(MSG_DECKS, library());
            break;
        case MSG_WRITE: {
            const auto [relative, contents] = splitLine(message.contents);
            if (const std::filesystem::path path = dataPath(relative); !path.empty()) {
                writeFile(path, contents);
            }
            break;
        }
        case MSG_READ: {
            const std::filesystem::path path = dataPath(message.contents);
            appload.send(MSG_FILE, message.contents + "\n" + (path.empty() ? "" : readFile(path)));
            break;
        }
        case MSG_MOVE: {
            const auto [from, to] = splitLine(message.contents);
            const std::filesystem::path source = dataPath(from), target = dataPath(to);
            std::error_code error;
            if (!source.empty() && !target.empty() && std::filesystem::exists(source)) {
                std::filesystem::create_directories(target.parent_path(), error);
                std::filesystem::rename(source, target, error);
            }
            break;
        }
        case MSG_REMOVE: {
            // Kept in the trash folder, in case
            const std::filesystem::path path = dataPath(message.contents);
            std::error_code error;
            if (!path.empty() && std::filesystem::exists(path)) {
                std::filesystem::create_directories(dataDir() / "trash", error);
                std::filesystem::rename(path, dataDir() / "trash" / path.filename(), error);
            }
            break;
        }
        case MSG_SHARE: {
            std::string url;
            if (message.contents == "on") {
                url = server.start(answer);
            } else {
                server.stop();
            }
            appload.send(MSG_SHARING, std::string("{\"on\":") + (url.empty() ? "false" : "true") + ",\"url\":" + jsonString(url) + "}");
            break;
        }
        case MSG_MKDIR: {
            std::error_code error;
            if (const std::filesystem::path path = dataPath(message.contents); !path.empty()) {
                std::filesystem::create_directories(path, error);
            }
            break;
        }
        default:
            std::cerr << "Unknown message type " << message.type << std::endl;
        }
    }
    return 0;
}
