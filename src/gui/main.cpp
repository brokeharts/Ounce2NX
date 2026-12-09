// Ounce2NX desktop app: everything from a game dump to a title on the
// console, with the checkout's own tools doing the work
// (tools/engine/o2n_engine.py). Linux first; Windows and macOS build too.
#include <borealis.hpp>

#include <cstdlib>
#include <cstring>
#include <filesystem>

#include "desk.hpp"
#include "engine.hpp"
#include "kit.hpp"
#include "screens.hpp"
#include "script.hpp"
#include "tasks.hpp"

#ifdef __APPLE__
#include <string>
#include <sys/stat.h>

// An app started from Finder or the Dock gets launchd's PATH
// (/usr/bin:/bin:/usr/sbin:/sbin), not the shell's: no Homebrew (its
// python3, ffmpeg, meson), no .NET, and /usr/bin/python3 may be older than
// the engine needs. Put those folders after what PATH has, where they exist.
static void extendMacPath()
{
    const char* cur = std::getenv("PATH");
    std::string path = cur && *cur ? cur : "/usr/bin:/bin:/usr/sbin:/sbin";
    const char* extra[] = { "/opt/homebrew/bin", "/opt/homebrew/sbin", "/usr/local/bin",
                            "/usr/local/share/dotnet" };
    // Homebrew's and .NET's first: launchd's PATH has /usr/bin, whose
    // python3 may be too old, and a shell's PATH has them first anyway.
    std::string front;
    for (const char* d : extra) {
        struct stat st;
        std::string padded = ":" + path + ":";
        if (stat(d, &st) == 0 && S_ISDIR(st.st_mode) &&
            padded.find(std::string(":") + d + ":") == std::string::npos) {
            front += std::string(d) + ":";
        }
    }
    if (!front.empty()) {
        setenv("PATH", (front + path).c_str(), 1);
    }
}
#endif

int main(int argc, char* argv[])
{
    using namespace o2n::gui;
#ifdef __APPLE__
    extendMacPath();
#endif
    for (int i = 1; i < argc; i++) {
        if (std::strcmp(argv[i], "-d") == 0) {
            brls::Logger::setLogLevel(brls::LogLevel::LOG_DEBUG);
        }
    }
    loadSettings();
    // O2N_GUI_REPO: a checkout for this run only (tests, screenshots).
    if (const char* r = std::getenv("O2N_GUI_REPO")) {
        settings().repo = r;
    } else if (enginePath(settings().repo).empty()) {
        std::string found = findRepo();
        if (!found.empty()) {
            settings().repo = found;
            saveSettings();
        }
    }
    // borealis reads ./resources/: the ones next to the executable.
    std::string dir = appDir();
    if (!dir.empty()) {
        std::error_code ec;
        std::filesystem::current_path(std::filesystem::u8path(dir), ec);
    }

    brls::Platform::APP_LOCALE_DEFAULT = brls::LOCALE_EN_US;
    // borealis loads a font of the Switch's button symbols for its button
    // hints and warns when resources/ has none. The window shows no button
    // hints, so the regular font stands in.
    brls::FontLoader::USER_ICON_PATH = brls::FontLoader::USER_FONT_PATH;
    if (!brls::Application::init()) {
        brls::Logger::error("borealis did not start");
        return EXIT_FAILURE;
    }
    brls::Application::createWindow("Ounce2NX");
    o2n::ui::applyStyle();
    brls::Application::getPlatform()->setThemeVariant(brls::ThemeVariant::DARK);
    o2n::desk::install();
    // Closing stops the app's commands (a shader pack build goes on): ask
    // first while one does work.
    o2n::desk::setCloseGuard([] {
        std::vector<std::string> work = o2n::gui::runningWork();
        if (work.empty()) {
            return false;
        }
        // Asked already, or another question is open: that one first.
        if (o2n::desk::dialogOpen()) {
            return true;
        }
        o2n::desk::confirm("Close Ounce2NX?",
                           o2n::gui::joinAnd(work) + " would stop.",
                           "Stop and close", [] { o2n::desk::closeWindow(); }, true);
        return true;
    });
    o2n::desk::setEscapeHandler([] { o2n::gui::gamesShowList(); });
    brls::Application::pushActivity(mainActivity());
    o2n::ui::script::start();
    refreshDoctor();
    refreshGames();

    while (brls::Application::mainLoop()) {
    }
    shutdown();
    return EXIT_SUCCESS;
}
