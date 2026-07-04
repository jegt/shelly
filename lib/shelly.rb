# frozen_string_literal: true

require_relative "shelly/version"
require_relative "shelly/error"
require_relative "shelly/client"
require_relative "shelly/discovery"

module Shelly
  def self.client(host, **options)
    Client.new(host, **options)
  end

  def self.discover(**options)
    Discovery.discover(**options)
  end

  def self.scan(**options)
    Discovery.scan(**options)
  end
end
