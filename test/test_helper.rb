# frozen_string_literal: true

$LOAD_PATH.unshift File.expand_path("../lib", __dir__)

require "minitest/autorun"
require "socket"
require "rshelly"

class HttpFixture
  attr_reader :port, :requests

  def initialize(routes)
    @routes = routes
    @requests = []
    @server = TCPServer.new("127.0.0.1", 0)
    @port = @server.addr[1]
    @running = true
    @thread = Thread.new { run }
  end

  def stop
    @running = false
    @server.close rescue nil
    @thread.join(1)
  end

  private

  def run
    while @running
      socket = @server.accept
      handle(socket)
    end
  rescue IOError
  end

  def handle(socket)
    request_line = socket.gets
    return socket.close unless request_line

    method, target = request_line.split
    headers = {}
    while (line = socket.gets)
      line = line.strip
      break if line.empty?

      key, value = line.split(":", 2)
      headers[key.downcase] = value.strip if key && value
    end

    body = nil
    if headers["content-length"]
      body = socket.read(headers["content-length"].to_i)
    end

    uri = URI(target)
    key = [method, uri.path]
    @requests << { method: method, path: uri.path, query: uri.query, body: body }
    request = { method: method, path: uri.path, query: uri.query, body: body }
    response = @routes.fetch(key) { [{ "error" => "not found", "path" => uri.path }, 404] }
    response = response.call(request) if response.respond_to?(:call)
    payload, status = response.is_a?(Array) ? response : [response, 200]
    json = JSON.generate(payload)

    socket.write "HTTP/1.1 #{status} OK\r\n"
    socket.write "Content-Type: application/json\r\n"
    socket.write "Content-Length: #{json.bytesize}\r\n"
    socket.write "Connection: close\r\n"
    socket.write "\r\n"
    socket.write json
  ensure
    socket.close rescue nil
  end
end
