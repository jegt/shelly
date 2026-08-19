# frozen_string_literal: true

require_relative "test_helper"
require "rbconfig"

class DiscoveryTest < Minitest::Test
  def test_parse_avahi_output
    output = '=;eth0;IPv4;shellyplus1-AABBCCDDEEFF;_http._tcp;local;shellyplus1-AABBCCDDEEFF.local;192.168.0.42;80;"gen=2" "fw_id=1.7.5"' + "\n"

    records = Shelly::Discovery.parse_avahi_output(output)

    assert_equal 1, records.length
    assert_equal "shellyplus1-AABBCCDDEEFF", records.first[:name]
    assert_equal "192.168.0.42", records.first[:ip]
    assert_equal 2, records.first[:gen]
    assert_equal "AABBCCDDEEFF", records.first[:mac]
  end

  def test_parse_dns_sd_browse
    output = <<~TEXT
      Browsing for _http._tcp.local
      DATE: ---Sat 04 Jul 2026---
      10:00:00.000  Add        3  4 local.               _http._tcp.          shellyplusrgbwpm-AABBCCDDEEFF
    TEXT

    assert_equal ["shellyplusrgbwpm-AABBCCDDEEFF"], Shelly::Discovery.parse_dns_sd_browse(output)
  end

  def test_link_local_ipv6_detection
    assert Shelly::Discovery.link_local_ipv6?("fe80::da85:acff:fe18:37ec")
    refute Shelly::Discovery.link_local_ipv6?("192.168.0.232")
  end

  def test_network_addresses_excludes_network_and_broadcast_for_cidr
    assert_equal ["192.168.0.1", "192.168.0.2"], Shelly::Discovery.network_addresses("192.168.0.0/30")
  end

  def test_network_addresses_accepts_single_ip
    assert_equal ["192.168.0.42"], Shelly::Discovery.network_addresses("192.168.0.42")
  end

  def test_scan_default_timeout_and_concurrency
    captured = nil
    singleton = class << Shelly::Discovery; self; end
    original = singleton.instance_method(:scan_addresses)
    singleton.define_method(:scan_addresses) do |addresses, **options|
      captured = options.merge(addresses: addresses)
      []
    end

    Shelly::Discovery.scan(network: "192.168.0.0/30")

    assert_equal ["192.168.0.1", "192.168.0.2"], captured[:addresses]
    assert_equal 5, captured[:timeout]
    assert_equal 32, captured[:concurrency]
  ensure
    singleton.define_method(:scan_addresses, original) if original
    singleton.send(:private, :scan_addresses) if singleton
  end

  def test_unverified_discovery_returns_string_keys
    singleton = class << Shelly::Discovery; self; end
    original_executable = singleton.instance_method(:executable?)
    original_avahi = singleton.instance_method(:discover_with_avahi)
    singleton.define_method(:executable?) { |name| name == "avahi-browse" }
    singleton.define_method(:discover_with_avahi) do |**|
      [{ source: "avahi", ip: "192.168.0.42", name: "shellyplus1-AABBCCDDEEFF", txt: { "gen" => "2" } }]
    end

    record = Shelly::Discovery.discover.first

    assert_equal "192.168.0.42", record["ip"]
    assert_equal "avahi", record["source"]
    assert_equal({ "gen" => "2" }, record["txt"])
    refute record.key?(:ip)
  ensure
    singleton.define_method(:executable?, original_executable) if original_executable
    singleton.define_method(:discover_with_avahi, original_avahi) if original_avahi
  end

  def test_verified_discovery_metadata_uses_string_keys
    record = { source: "avahi", ip: "192.168.0.42", name: "shellyplus1-AABBCCDDEEFF" }
    client = Object.new
    client.define_singleton_method(:normalized_info) { { "ip" => "192.168.0.42", "gen" => 2 } }

    singleton = class << Shelly::Client; self; end
    original_new = singleton.instance_method(:new)
    singleton.define_method(:new) { |*| client }
    devices = begin
      Shelly::Discovery.send(:verify_records, [record], timeout: 1, concurrency: 1, client_options: {})
    ensure
      singleton.define_method(:new, original_new)
    end

    assert_equal "avahi", devices.first.dig("discovery", "source")
    refute devices.first["discovery"].key?(:source)
  end

  def test_avahi_timeout_includes_process_shutdown_grace
    captured_timeout = nil
    successful_status = Object.new
    successful_status.define_singleton_method(:success?) { true }
    output = '=;eth0;IPv4;shellyplus1-AABBCCDDEEFF;_http._tcp;local;shelly.local;192.168.0.42;80;"gen=2"' + "\n"
    singleton = class << Shelly::Discovery; self; end
    original_capture = singleton.instance_method(:capture_command_for)
    singleton.define_method(:capture_command_for) do |seconds, *|
      captured_timeout = seconds
      [output, successful_status]
    end

    records = Shelly::Discovery.discover_with_avahi(timeout: 2.5)

    assert_equal 3.5, captured_timeout
    assert_equal "192.168.0.42", records.first[:ip]
  ensure
    singleton.define_method(:capture_command_for, original_capture) if original_capture
    singleton.send(:private, :capture_command_for) if singleton
  end

  def test_timed_command_is_terminated_and_raises
    started_at = Process.clock_gettime(Process::CLOCK_MONOTONIC)

    error = assert_raises(Shelly::DiscoveryError) do
      Shelly::Discovery.send(
        :capture_command_for,
        0.05,
        RbConfig.ruby,
        "-e",
        "sleep 2"
      )
    end

    elapsed = Process.clock_gettime(Process::CLOCK_MONOTONIC) - started_at
    assert_includes error.message, "timed out after 0.05 seconds"
    assert_operator elapsed, :<, 1.5
  end
end
