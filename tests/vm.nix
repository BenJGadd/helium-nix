# The check every release has to pass: a NixOS VM with Mesa's software drivers, which NixOS
# sets up the same way as a real GPU's. Helium runs as a normal user in a Wayland session with
# no X server, with its sandbox on.
{ pkgs, helium }:
let
  # The same package with an initial_preferences file. Helium's services are off in a new
  # profile unless this turns them on.
  withPreferences = helium.override {
    initialPreferences.helium.services.enabled = true;
  };
in
pkgs.testers.runNixOSTest {
  name = "helium";

  nodes.machine = {
    hardware.graphics.enable = true;
    fonts.packages = [ pkgs.dejavu_fonts ];
    users.users.alice.isNormalUser = true;
    environment.etc."chromium/policies/managed/test.json".text = builtins.toJSON {
      ExtensionInstallForcelist = [ ];
    };
    environment.systemPackages = [
      helium
      pkgs.curl
      pkgs.jq
    ];
    virtualisation.memorySize = 4096;
    virtualisation.cores = 2;
  };

  testScript = ''
    machine.wait_for_unit("multi-user.target")

    version = machine.succeed("su - alice -c 'helium --version'").strip()
    assert "${helium.version}" in version, version
    print(version)

    # Runs a program as alice in the Wayland session, as a unit, so it can be stopped whole.
    def run(unit, command):
        machine.succeed(
            f"systemd-run --unit={unit} --uid=alice --setenv=XDG_RUNTIME_DIR=/tmp/alice-run "
            f"--setenv=WAYLAND_DISPLAY=wayland-1 --setenv=WLR_BACKENDS=headless "
            f"--setenv=WLR_RENDERER=pixman {command}"
        )

    # sway on a virtual screen, without Xwayland.
    machine.succeed("install -d -m 700 -o alice /tmp/alice-run")
    machine.succeed("printf 'xwayland disable\\n' > /tmp/sway.conf")
    # sway-unwrapped: the wrapped sway starts a D-Bus session first, which this VM has no use for.
    run("sway", "${pkgs.sway-unwrapped}/bin/sway -c /tmp/sway.conf")
    machine.wait_until_succeeds("ls /tmp/alice-run/wayland-1", timeout=60)

    def open_page(unit, flags):
        # Opens tests/webgl.html in a window and returns the WebGL renderer it got.
        run(unit, f"helium {flags} --user-data-dir=/tmp/{unit} --no-first-run "
                  "--remote-debugging-port=9222 file://${./webgl.html}")
        return machine.wait_until_succeeds(
            "curl -fsS localhost:9222/json | jq -re '.[] | .title | select(startswith(\"RENDERER=\"))'",
            timeout=90,
        ).strip()

    def unit_log(unit):
        return machine.succeed(f"journalctl -u {unit} | tail -20")

    # Chromium refuses Mesa's software driver as a GPU. --ignore-gpu-blocklist lifts that, here
    # only; a real GPU needs no flag. SwiftShader would mean Helium fell back to its own
    # software renderer instead of finding the system's driver.
    got = open_page("helium-gl", "--ignore-gpu-blocklist")
    print("OpenGL ->", got)
    assert "llvmpipe" in got and "SwiftShader" not in got, got + unit_log("helium-gl")

    # Helium tells each process it starts which display system it chose. No flag asks for
    # Wayland, and there is no X server to fall back to.
    platform = machine.succeed(
        "tr '\\0' ' ' < /proc/$(pgrep -u alice -f -- '--type=gpu-process' | head -1)/cmdline "
        "| grep -o -- '--ozone-platform=[a-z]*' || echo none"
    ).strip()
    print("display system:", platform)
    assert platform == "--ozone-platform=wayland", platform

    # The sandbox: each page runs in its own namespaces under a seccomp filter. Chromium would
    # start them without either if it could not set them up.
    init = machine.succeed("readlink /proc/1/ns/pid").strip()
    renderers = machine.succeed("pgrep -u alice -f -- '--type=renderer'").split()
    assert renderers, "no renderer processes"
    for pid in renderers:
        status = machine.succeed(f"grep '^Seccomp:' /proc/{pid}/status").split()[1]
        assert status == "2", f"renderer {pid} has no seccomp filter"
        own = machine.succeed(f"readlink /proc/{pid}/ns/pid").strip()
        assert own != init, f"renderer {pid} shares the system's PID namespace"
    machine.fail("pgrep -u alice -f -- --no-sandbox")
    print("sandbox on")

    # Managed policies: /etc/chromium/policies/managed/ reaches inside the FHS environment.
    gpu_pid = machine.succeed("pgrep -u alice -f -- '--type=gpu-process' | head -1").strip()
    machine.succeed(
        f"jq -e '.ExtensionInstallForcelist == []' /proc/{gpu_pid}/root/etc/chromium/policies/managed/test.json"
    )
    print("/etc/chromium policies mounted")
    machine.succeed("systemctl stop helium-gl")

    got = open_page("helium-vulkan", "--ignore-gpu-blocklist --use-angle=vulkan --enable-features=Vulkan")
    print("Vulkan ->", got)
    assert "llvmpipe" in got and "SwiftShader" not in got, got + unit_log("helium-vulkan")
    machine.succeed("systemctl stop helium-vulkan")

    # initial_preferences: a new profile starts with the setting it holds. Chromium reads the
    # file only on a profile's first run, so this run leaves out --no-first-run.
    run("helium-prefs", "${withPreferences}/bin/helium --user-data-dir=/tmp/helium-prefs about:blank")
    machine.wait_until_succeeds("test -s /tmp/helium-prefs/Default/Preferences", timeout=90)
    machine.succeed("systemctl stop helium-prefs")
    preferences = "/tmp/helium-prefs/Default/Preferences"
    status, _ = machine.execute(f"jq -e '.helium.services.enabled == true' {preferences}")
    assert status == 0, machine.succeed(f"jq -c '.helium // \"no helium key\"' {preferences}")
    print("initial_preferences applied")
  '';
}
