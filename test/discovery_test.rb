# frozen_string_literal: true

require_relative "test_helper"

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
end
