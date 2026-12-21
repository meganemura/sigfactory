# frozen_string_literal: true

require "net/http"
require "stringio"
require "tmpdir"
require "fileutils"

Dir.mktmpdir do |dir|
  %w[YieldSource YieldOutput YieldBranch].each { FileUtils.cp(File.join(__dir__, "#{_1}.lean"), dir) }
  raise unless system({"SIGFACTORY_LEAN_CACHE" => dir}, File.expand_path("../../bin/lean-run", __dir__),
                      "--check", File.join(dir, "YieldBranch.lean"))
end

# No network. Preserve Net::HTTP#request and #transport_request.
class MemoryHTTP < Net::HTTP
  def begin_transport(*) = nil
  def end_transport(*) = nil
  def connect = raise("unexpected network")
end

def client
  http = MemoryHTTP.new("example.invalid", 80, nil)
  http.instance_variable_set(:@started, true)
  http.instance_variable_set(:@socket, Net::BufferedIO.new(StringIO.new("HTTP/1.1 204 No Content\r\n\r\n")))
  http
end

def relay(http, req, take, guard)
  http.request(req) do |response|
    yield response if take && (!guard || block_given?)
  end
end

def request
  req = Net::HTTP::Get.new("/")
  def req.exec(*) = nil
  req
end

seen = []
relay(client, request, true, false) { |v| seen << v.class }
raise unless seen == [Net::HTTPNoContent]
relay(client, request, false, false)
relay(client, request, true, true)
begin
  relay(client, request, true, false)
  raise "missing block did not fail"
rescue LocalJumpError
end

# The catch in transport_request also admits non-local exits from exec.
other = Object.new
def other.reading_body(*) = yield
req = request
req.define_singleton_method(:exec) { |*| throw :response, other }
relay(client, req, true, false) { |v| seen << v.class }
raise unless seen.last == Object
puts "Normal 204, branch skip, guard, missing block and replacement checked"
