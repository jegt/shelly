# frozen_string_literal: true

require_relative "rshelly/version"
require_relative "rshelly/error"
require_relative "rshelly/client"
require_relative "rshelly/discovery"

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
