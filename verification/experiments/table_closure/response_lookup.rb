# frozen_string_literal: true

require "json"
require_relative "response_sources"

module ResponseLookup
  module_function

  def matches?(mods, receiver, method, owner, file, line)
    chain = mods.fetch(receiver).fetch("objects")
    chain.each do |ancestor|
      entries = mods.dig(ancestor, "methods")
      return false unless entries
      next unless entries.key?(method)

      source = entries.fetch(method)
      return ancestor == owner && source.is_a?(Array) && source.first.is_a?(String) &&
             source.first.end_with?("/rails-439aad5ac9b0/actionpack/lib/#{file}.rb") &&
             source[1, 2] == [line, method]
    end
    false
  end

  def report(project, pack, rack)
    ResponseSources.verify!(pack)
    raise "Metal changed" unless Digest::SHA256.file(File.join(pack, "lib/action_controller/metal.rb")).hexdigest ==
                                "42412cd4774a5a591c1c17984b72f11a0f033f6d545cdda2802a06d94792d1d3"
    raise "Rack changed" unless File.basename(rack) == "rack-3.2.9" &&
                                Digest::SHA256.file(File.join(rack, "lib/rack/headers.rb")).hexdigest ==
                                "deb54188fe4ce4cda7a0ae77bb924b7ab104cd4fa5e5306dab407f11a9148dea"
    mods = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
    metal = "ActionController::Metal"
    controllers = mods.select { |_, m| m["class"] && m.fetch("objects").include?(metal) }.keys
    raise "Empty class set" if controllers.empty?
    p controllers.map { matches?(mods, _1, "headers", metal, "action_controller/metal", 258) }.tally
    response = "ActionDispatch::Response"
    test = "ActionDispatch::TestResponse"
    cache = "ActionDispatch::Http::Cache::Response"
    [response, test].each do |klass|
      checks = { "initialize" => 196, "headers" => 83 }.map do |method, line|
        matches?(mods, klass, method, response, "action_dispatch/http/response", line)
      end
      { "cache_control" => 179, "prepare_cache_control!" => 289, "cache_control_headers" => 271 }.each do |method, line|
        checks << matches?(mods, klass, method, cache, "action_dispatch/http/cache", line)
      end
      p [klass, checks]
    end
  end
end

ResponseLookup.report(*ARGV) if $PROGRAM_NAME == __FILE__
