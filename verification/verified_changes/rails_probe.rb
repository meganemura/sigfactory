# frozen_string_literal: true

# Start with --disable-gems so initializers cannot establish their own baseline.
require_relative "core_probe"

module RailsProbe
  module_function

  def observe(call, *args)
    file, line = call.source_location
    events = []
    trace = TracePoint.new(:call, :c_call) do |tp|
      next unless %i[to_s strip gsub gsub!].include?(tp.callee_id)
      next unless tp.path == file && tp.lineno >= line
      receiver = tp.self
      name = tp.callee_id
      method = receiver.method(name)
      # Ignore only the empty eigenclass created by reflection itself.
      eigen = receiver.singleton_class
      order = eigen.ancestors.reject { _1 == eigen }
      slots = CoreProbe.chain(receiver, name)
      index = order.index(method.owner)
      if tp.event != :c_call || tp.defined_class != method.owner || !index || slots.last == 9
        slots = [9]
      else
        slots = Array.new(index, 0) + [slots.last]
      end
      events << { selector: name, line: tp.lineno, ancestors: order.map(&:name),
                  owner: tp.defined_class.name, source: method.source_location,
                  event: tp.event, slots: slots.join(",") }
    end
    trace.enable(target_thread: Thread.current) { call.call(*args) }
    { file: file && file.delete_prefix("#{Dir.pwd}/"), definition: line, events: events }
  end
end

if $PROGRAM_NAME == __FILE__
  abort unless ENV["RAILS_ENV"] == "test"
  require "rubygems"
  require File.expand_path("config/environment")
  abort unless Rails.env.test? && Rails.application.initialized?
  ActiveRecord::Migration.verbose = false
  load "db/schema.rb"
  rows = {
    :title= => RailsProbe.observe(Story.new.method(:title=), +" hello!"),
    username_regex_s: RailsProbe.observe(Username.method(:username_regex_s)),
    username_regex_html: RailsProbe.observe(Username.method(:username_regex_html))
  }
  File.write(ARGV.fetch(0), JSON.generate(ruby: RUBY_VERSION, rails: Rails.version, rows: rows))
end
