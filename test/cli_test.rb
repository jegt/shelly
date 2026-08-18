# frozen_string_literal: true

require "stringio"
require_relative "test_helper"
require "rshelly/cli"

class CLITest < Minitest::Test
  def teardown
    @server&.stop
  end

  def test_switch_command
    @server = HttpFixture.new(
      ["GET", "/shelly"] => { "type" => "SHSW-1" },
      ["GET", "/relay/0"] => { "ison" => false }
    )
    stdout = StringIO.new
    stderr = StringIO.new

    status = Shelly::CLI.new(["--json", "switch", "127.0.0.1:#{@server.port}", "on"], stdout: stdout, stderr: stderr).run

    assert_equal 0, status
    assert_empty stderr.string
    assert_equal "turn=on", @server.requests.last[:query]
  end

  def test_switch_command_accepts_id_option
    @server = HttpFixture.new(
      ["GET", "/shelly"] => { "gen" => 2 },
      ["POST", "/rpc"] => method(:rpc_response)
    )
    stdout = StringIO.new
    stderr = StringIO.new

    status = Shelly::CLI.new(["--json", "switch", "127.0.0.1:#{@server.port}", "get", "--id", "1"], stdout: stdout, stderr: stderr).run

    assert_equal 0, status
    assert_empty stderr.string
    request = JSON.parse(@server.requests.last[:body])
    assert_equal "Switch.GetStatus", request["method"]
    assert_equal 1, request.dig("params", "id")
  end

  def test_switch_command_defaults_to_human_output
    @server = HttpFixture.new(
      ["GET", "/shelly"] => { "type" => "SHSW-1" },
      ["GET", "/relay/0"] => { "ison" => false, "power" => 12.4, "temperature" => 44.5 }
    )
    stdout = StringIO.new
    stderr = StringIO.new

    status = Shelly::CLI.new(["switch", "127.0.0.1:#{@server.port}", "get"], stdout: stdout, stderr: stderr).run

    assert_equal 0, status
    assert_empty stderr.string
    assert_equal "switch:0 off (power 12.4 W, temp 44.5 C)\n", stdout.string
  end

  def test_scan_command_passes_options
    captured = nil
    original = Shelly::Discovery.method(:scan)
    Shelly::Discovery.define_singleton_method(:scan) do |**options|
      captured = options
      [{ "ip" => "192.168.0.41", "gen" => 2 }]
    end

    stdout = StringIO.new
    stderr = StringIO.new
    status = Shelly::CLI.new(
      ["--json", "--timeout", "0.5", "scan", "192.168.0.0/30", "--concurrency", "4", "--max-hosts", "10"],
      stdout: stdout,
      stderr: stderr
    ).run

    assert_equal 0, status
    assert_empty stderr.string
    assert_equal "192.168.0.0/30", captured[:network]
    assert_equal 0.5, captured[:timeout]
    assert_equal 4, captured[:concurrency]
    assert_equal 10, captured[:max_hosts]
    assert_equal({ timeout: 0.5 }, captured[:client_options])
    assert_equal "192.168.0.41", JSON.parse(stdout.string).first["ip"]
  ensure
    Shelly::Discovery.define_singleton_method(:scan, original)
  end

  def test_discover_command_passes_verify_concurrency
    captured = nil
    original = Shelly::Discovery.method(:discover)
    Shelly::Discovery.define_singleton_method(:discover) do |**options|
      captured = options
      [{ "ip" => "192.168.0.41", "gen" => 2 }]
    end

    stdout = StringIO.new
    stderr = StringIO.new
    status = Shelly::CLI.new(
      ["--json", "--timeout", "2.5", "discover", "--verify", "--concurrency", "7"],
      stdout: stdout,
      stderr: stderr
    ).run

    assert_equal 0, status
    assert_empty stderr.string
    assert_equal true, captured[:verify]
    assert_equal 2.5, captured[:timeout]
    assert_equal 7, captured[:concurrency]
    assert_equal({ timeout: 2.5 }, captured[:client_options])
    assert_equal "192.168.0.41", JSON.parse(stdout.string).first["ip"]
  ensure
    Shelly::Discovery.define_singleton_method(:discover, original)
  end

  def test_scan_command_defaults_to_human_table
    original = Shelly::Discovery.method(:scan)
    Shelly::Discovery.define_singleton_method(:scan) do |**|
      [{
        "ip" => "192.168.0.41",
        "gen" => 2,
        "model" => "Plus1",
        "name" => "Pump",
        "hostname" => "shelly-pump",
        "firmware" => "1.7.5",
        "update" => { "has_update" => false, "current_version" => "20260214-114447/1.7.5-g9979d16" },
        "raw" => { "wifi" => { "ssid" => "Internal", "rssi" => -61 } }
      }]
    end

    stdout = StringIO.new
    stderr = StringIO.new
    status = Shelly::CLI.new(["--timeout", "0.5", "scan", "192.168.0.0/30"], stdout: stdout, stderr: stderr).run

    assert_equal 0, status
    assert_empty stderr.string
    assert_includes stdout.string, "IP"
    assert_includes stdout.string, "Pump"
    assert_includes stdout.string, "Internal"
    refute_match(/\A\[/, stdout.string)
  ensure
    Shelly::Discovery.define_singleton_method(:scan, original)
  end

  def test_reboot_command
    @server = HttpFixture.new(
      ["GET", "/shelly"] => { "gen" => 2 },
      ["POST", "/rpc"] => method(:rpc_response)
    )
    stdout = StringIO.new
    stderr = StringIO.new

    status = Shelly::CLI.new(["--json", "reboot", "127.0.0.1:#{@server.port}"], stdout: stdout, stderr: stderr).run

    assert_equal 0, status
    assert_empty stderr.string
    assert_equal "Shelly.Reboot", JSON.parse(@server.requests.last[:body])["method"]
    assert_equal true, JSON.parse(stdout.string)["reboot"]
  end

  def test_rpc_command_formats_nested_empty_hashes
    @server = HttpFixture.new(
      ["POST", "/rpc"] => { "id" => 1, "result" => { "sys" => { "available_updates" => {} } } }
    )
    stdout = StringIO.new
    stderr = StringIO.new

    status = Shelly::CLI.new(["rpc", "127.0.0.1:#{@server.port}", "Shelly.GetStatus"], stdout: stdout, stderr: stderr).run

    assert_equal 0, status
    assert_empty stderr.string
    assert_includes stdout.string, "available_updates:\n    {}"
  end

  def test_wifi_command
    @server = HttpFixture.new(
      ["GET", "/shelly"] => { "gen" => 2 },
      ["POST", "/rpc"] => method(:rpc_response)
    )
    stdout = StringIO.new
    stderr = StringIO.new

    status = Shelly::CLI.new(
      [
        "--json",
        "wifi",
        "127.0.0.1:#{@server.port}",
        "secondary",
        "NewNet",
        "secret",
        "--ip",
        "192.168.10.44"
      ],
      stdout: stdout,
      stderr: stderr
    ).run

    assert_equal 0, status
    assert_empty stderr.string
    payload = JSON.parse(@server.requests.last[:body])
    sta = payload.dig("params", "config", "sta1")
    assert_equal "WiFi.SetConfig", payload["method"]
    assert_equal "NewNet", sta["ssid"]
    assert_equal "secret", sta["pass"]
    assert_equal "static", sta["ipv4mode"]
    assert_equal "192.168.10.1", sta["gw"]
    assert_equal "192.168.10.1", sta["nameserver"]
    assert_equal true, JSON.parse(stdout.string)["ok"]
  end

  def test_help_command_for_specific_command
    stdout = StringIO.new
    stderr = StringIO.new

    status = Shelly::CLI.new(["help", "wifi"], stdout: stdout, stderr: stderr).run

    assert_equal 0, status
    assert_empty stderr.string
    assert_includes stdout.string, "shelly wifi HOST primary|secondary SSID PASSWORD"
    assert_includes stdout.string, "Static defaults"
  end

  def test_command_help_flag
    stdout = StringIO.new
    stderr = StringIO.new

    status = Shelly::CLI.new(["scan", "--help"], stdout: stdout, stderr: stderr).run

    assert_equal 0, status
    assert_empty stderr.string
    assert_includes stdout.string, "shelly scan [CIDR]"
    assert_includes stdout.string, "without using mDNS"
  end

  def test_global_help_flag
    stdout = StringIO.new
    stderr = StringIO.new

    status = Shelly::CLI.new(["--help"], stdout: stdout, stderr: stderr).run

    assert_equal 0, status
    assert_empty stderr.string
    assert_includes stdout.string, "Usage:"
    assert_includes stdout.string, "shelly help [COMMAND]"
  end

  def test_global_version_flag
    stdout = StringIO.new
    stderr = StringIO.new

    status = Shelly::CLI.new(["--version"], stdout: stdout, stderr: stderr).run

    assert_equal 0, status
    assert_empty stderr.string
    assert_equal "#{Shelly::VERSION}\n", stdout.string
  end

  private

  def rpc_response(request)
    payload = JSON.parse(request[:body])
    result = payload["method"] == "WiFi.SetConfig" ? { "ok" => true } : { "id" => payload.dig("params", "id"), "output" => false }
    { "id" => payload["id"], "result" => result }
  end
end
