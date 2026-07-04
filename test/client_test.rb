# frozen_string_literal: true

require_relative "test_helper"

class ClientTest < Minitest::Test
  def teardown
    @server&.stop
  end

  def test_gen1_switch_meter_and_update
    @server = HttpFixture.new(
      ["GET", "/shelly"] => { "type" => "SHPLG-S", "fw" => "1.0" },
      ["GET", "/relay/0"] => { "ison" => true },
      ["GET", "/meter/0"] => { "power" => 12.3, "counters" => [123.0] },
      ["GET", "/ota"] => { "has_update" => true, "new_version" => "1.1" }
    )
    client = Shelly::Client.new("127.0.0.1:#{@server.port}")

    assert_equal 1, client.gen
    assert_equal "PlugS", client.normalized_info["model"]
    assert_equal({ "ison" => true }, client.switch_status)
    assert_equal 12.3, client.meter_status["power"]
    assert_equal true, client.update_info["has_update"]

    client.switch_set(on: false)
    assert_equal "turn=off", @server.requests.last[:query]
  end

  def test_gen1_update_new_version_is_nil_when_same_as_current
    @server = HttpFixture.new(
      ["GET", "/shelly"] => { "type" => "SHPLG-S", "fw" => "1.0" },
      ["GET", "/ota"] => { "has_update" => false, "new_version" => "1.0" }
    )
    client = Shelly::Client.new("127.0.0.1:#{@server.port}")

    assert_nil client.update_info["new_version"]
  end

  def test_gen1_reboot
    @server = HttpFixture.new(
      ["GET", "/shelly"] => { "type" => "SHPLG-S" },
      ["GET", "/reboot"] => "ok"
    )
    client = Shelly::Client.new("127.0.0.1:#{@server.port}")

    assert_equal({ "reboot" => true, "response" => "ok" }, client.reboot)
    assert_equal "/reboot", @server.requests.last[:path]
  end

  def test_gen1_set_secondary_wifi_static
    @server = HttpFixture.new(
      ["GET", "/shelly"] => { "type" => "SHPLG-S" },
      ["GET", "/settings/sta1"] => { "enabled" => true }
    )
    client = Shelly::Client.new("127.0.0.1:#{@server.port}")

    assert_equal({ "enabled" => true }, client.set_wifi(
      slot: :secondary,
      ssid: "NewNet",
      password: "secret",
      ip: "192.168.4.25"
    ))

    query = URI.decode_www_form(@server.requests.last[:query]).to_h
    assert_equal "/settings/sta1", @server.requests.last[:path]
    assert_equal "1", query["enabled"]
    assert_equal "NewNet", query["ssid"]
    assert_equal "secret", query["key"]
    assert_equal "static", query["ipv4_method"]
    assert_equal "192.168.4.25", query["ip"]
    assert_equal "255.255.255.0", query["netmask"]
    assert_equal "192.168.4.1", query["gateway"]
    assert_equal "192.168.4.1", query["dns"]
  end

  def test_gen2_rpc_switch_rgbw_and_temperature
    @server = HttpFixture.new(
      ["GET", "/shelly"] => { "gen" => 2, "model" => "SNSW-001X16EU", "fw_id" => "1.7.5" },
      ["POST", "/rpc"] => method(:rpc_response)
    )
    client = Shelly::Client.new("127.0.0.1:#{@server.port}")

    assert_equal 2, client.gen
    assert_equal({ "output" => false }, client.switch_set(on: false))
    assert_equal({ "tC" => 21.2 }, client.temperature_status(id: 100))
    assert_equal({ "id" => 0, "output" => true, "brightness" => 50 }, client.light_status)
    assert_equal({ "output" => true, "white" => 120 }, client.rgbw_set(on: true, white: 120, transition_duration: 3))
    assert_equal({ "output" => true }, client.rpc("Switch.Set", id: 0, on: true))

    methods = @server.requests.select { |request| request[:path] == "/rpc" }.map do |request|
      JSON.parse(request[:body])["method"]
    end
    assert_includes methods, "Switch.Set"
    assert_includes methods, "Temperature.GetStatus"
    assert_includes methods, "Light.GetStatus"
    assert_includes methods, "RGBW.Set"
  end

  def test_gen2_reboot
    @server = HttpFixture.new(
      ["GET", "/shelly"] => { "gen" => 2 },
      ["POST", "/rpc"] => method(:rpc_response)
    )
    client = Shelly::Client.new("127.0.0.1:#{@server.port}")

    assert_equal({ "reboot" => true }, client.reboot)
    assert_equal "Shelly.Reboot", JSON.parse(@server.requests.last[:body])["method"]
  end

  def test_gen2_set_primary_wifi_dhcp
    @server = HttpFixture.new(
      ["GET", "/shelly"] => { "gen" => 2 },
      ["POST", "/rpc"] => method(:rpc_response)
    )
    client = Shelly::Client.new("127.0.0.1:#{@server.port}")

    assert_equal({}, client.set_wifi(slot: :primary, ssid: "NewNet", password: "secret"))

    payload = JSON.parse(@server.requests.last[:body])
    sta = payload.dig("params", "config", "sta")
    assert_equal "WiFi.SetConfig", payload["method"]
    assert_equal "NewNet", sta["ssid"]
    assert_equal "secret", sta["pass"]
    assert_equal true, sta["enable"]
    assert_equal "dhcp", sta["ipv4mode"]
    refute sta.key?("ip")
  end

  def test_gen2_set_secondary_wifi_static_with_overrides
    @server = HttpFixture.new(
      ["GET", "/shelly"] => { "gen" => 2 },
      ["POST", "/rpc"] => method(:rpc_response)
    )
    client = Shelly::Client.new("127.0.0.1:#{@server.port}")

    client.set_wifi(
      slot: "wifi2",
      ssid: "NewNet",
      password: "secret",
      ip: "10.20.30.40",
      netmask: "255.255.0.0",
      gw: "10.20.0.1",
      dns: "10.20.0.53"
    )

    sta = JSON.parse(@server.requests.last[:body]).dig("params", "config", "sta1")
    assert_equal "static", sta["ipv4mode"]
    assert_equal "10.20.30.40", sta["ip"]
    assert_equal "255.255.0.0", sta["netmask"]
    assert_equal "10.20.0.1", sta["gw"]
    assert_equal "10.20.0.53", sta["nameserver"]
  end

  def test_rpc_error_raises
    @server = HttpFixture.new(
      ["GET", "/shelly"] => { "gen" => 2 },
      ["POST", "/rpc"] => { "id" => 1, "error" => { "message" => "bad method" } }
    )
    client = Shelly::Client.new("127.0.0.1:#{@server.port}")

    assert_raises(Shelly::RpcError) { client.rpc("Nope") }
  end

  def test_normalized_info_merges_info_config_status
    @server = HttpFixture.new(
      ["GET", "/shelly"] => { "gen" => 2, "model" => "SNSW-001X16EU", "fw_id" => "1.7.5" },
      ["POST", "/rpc"] => method(:info_rpc_response)
    )
    client = Shelly::Client.new("127.0.0.1:#{@server.port}")

    info = client.normalized_info

    assert_equal 2, info["gen"]
    assert_equal "SNSW-001X16EU", info["model_id"]
    assert_equal "Shelly1MiniG3", info["model"]
    assert_equal "AABBCCDDEEFF", info["mac"]
    assert_equal "Test Relay", info["name"]
    assert_equal "shelly-test", info["hostname"]
    assert_equal false, info["update"]["has_update"]
  end

  private

  def rpc_response(request)
    payload = JSON.parse(request[:body])
    result = case payload["method"]
    when "Switch.Set" then { "output" => payload.dig("params", "on") }
    when "Temperature.GetStatus" then { "tC" => 21.2 }
    when "Light.GetStatus" then { "id" => 0, "output" => true, "brightness" => 50 }
    when "RGBW.Set" then { "output" => payload.dig("params", "on"), "white" => payload.dig("params", "white") }
    else {}
    end
    { "id" => payload["id"], "result" => result }
  end

  def info_rpc_response(request)
    payload = JSON.parse(request[:body])
    result = case payload["method"]
    when "Shelly.GetConfig"
      { "sys" => { "device" => { "name" => "Test Relay", "hostname" => "shelly-test", "mac" => "AABBCCDDEEFF" } }, "app" => "Shelly1MiniG3" }
    when "Shelly.GetStatus"
      { "sys" => { "available_updates" => {} } }
    else
      {}
    end
    { "id" => payload["id"], "result" => result }
  end
end
