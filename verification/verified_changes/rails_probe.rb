# frozen_string_literal: true

# Start with --disable-gems so initializers cannot establish their own baseline.
require_relative "core_probe"

module RailsProbe
  module_function

  JOIN = Array.instance_method(:join)

  # Follow the actual callback, retaining the returned object until entry.
  def callback(story)
    call = story.method(:fix_bogus_chars)
    setter = story.method(:title=)
    file, line = call.source_location
    returned = argument = join_line = nil
    events = []
    trace = TracePoint.new(:c_return, :call) do |tp|
      next unless tp.path == file
      if tp.event == :c_return && tp.method_id == :join && tp.lineno.between?(line, setter.source_location.last - 1)
        next unless tp.defined_class == Array && tp.self.method(:join).unbind == JOIN &&
                    JOIN.source_location.nil? && tp.self.singleton_class.ancestors[1] == Array
        join_line = tp.lineno
        returned = tp.return_value
        events << :join
      elsif tp.event == :call && tp.method_id == :title= && tp.self.equal?(story) && tp.defined_class == Story
        argument = tp.binding.local_variable_get(:t)
        events << :setter
      end
    end
    row = trace.enable(target_thread: Thread.current) { observe(setter, invoke: call) }
    raise "unconfirmed callback edge" unless events == %i[join setter] &&
      returned.instance_of?(String) && returned.equal?(argument)
    row.merge(edge: { producer: "Array#join", line: join_line, returned: returned.object_id, argument: argument.object_id })
  end

  def observe(call, *args, invoke: call)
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
    trace.enable(target_thread: Thread.current) { invoke.call(*args) }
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
  story = Story.new
  story[:title] = "hello\u00a0world!"
  rows[:callback] = RailsProbe.callback(story)
  File.write(ARGV.fetch(0), JSON.generate(ruby: RUBY_VERSION, rails: Rails.version, rows: rows))
end
