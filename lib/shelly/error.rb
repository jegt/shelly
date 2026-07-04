# frozen_string_literal: true

module Shelly
  Error = Class.new(StandardError)
  HttpError = Class.new(Error)
  RpcError = Class.new(Error)
  UnsupportedDeviceError = Class.new(Error)
  DiscoveryError = Class.new(Error)
end
