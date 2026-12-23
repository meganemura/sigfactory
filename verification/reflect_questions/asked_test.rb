# frozen_string_literal: true

# Which questions Reflect asks a class of the app by a method that the class
# may define itself, as `def self.hash(text)` or `def self.send(message)` do.
# Each class or module below answers every name Ruby gives a class, writes
# down who asked, and hands the question on to Ruby, so one run finds all.
# Then each question found is given to a class of its own that wants four
# arguments, as the project's test does, and `sigfactory rbs` must still end.
#
#   bundle exec ruby -Itest PATH      from a checkout, with the shop's bundle
require "test_helper"
class AskedTest < Minitest::Test
  # singleton_class and is_a? stop the app's own boot.
  OUT = %i[singleton_class is_a? __id__ __send__ initialize].freeze
  NAMES = (Class.new.methods + Class.private_instance_methods(false) + Module.private_instance_methods(false)).uniq.sort - OUT
  KINDS = {
    "class" => ["class AskedClass", "AskedClass"], "module" => ["module AskedModule", "AskedModule"], "model" => ["class AskedModel < ApplicationRecord\n  self.table_name = \"orders\"", "AskedModel"],
    "controller" => ["class AskedController < ActionController::Base\n  def show = head(:ok)", "AskedController"], "concern" => ["module AskedConcern\n  extend ActiveSupport::Concern", "AskedConcern"]
  }.freeze
  FOLDERS = { "controller" => "app/controllers" }.freeze
  def body(name, log) = "  def self.#{name}(*given, **more, &block)\n    from = caller_locations(1, 3).find { !_1.path.to_s.start_with?(\"<internal\") }\n    ::File.write(#{log.inspect}, \"#{name}\\t\#{from.path}:\#{from.lineno}\\n\", mode: \"a\") if from.path.to_s.include?(\"/lib/sigfactory/\")\n    super\n  end\n"

  def test_questions
    log = File.join(Dir.mktmpdir, "asked.txt")
    asked = {} #: Hash[String, Array[String]]
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      KINDS.each { |kind, (head, name)| FileUtils.mkdir_p(File.join(dir, FOLDERS.fetch(kind, "app/models"))); File.write(File.join(dir, FOLDERS.fetch(kind, "app/models"), "#{name.gsub(/(?<=[a-z])(?=[A-Z])/, "_").downcase}.rb"), "#{head}\n  def total = 1\n#{NAMES.map { body(_1, "#{log}.#{kind}") }.join}end\n") }
      status, _, err = Shop.sigfactory(dir, "rbs")
      puts err.lines.first(6).join unless status.zero?
      KINDS.each_key { |kind| asked[kind] = File.exist?("#{log}.#{kind}") ? File.readlines("#{log}.#{kind}", chomp: true).uniq : [] }
    end
    asked.each { |kind, lines| puts "#{kind}: #{lines.size}"; lines.group_by { _1.split("\t").first }.sort.each { |name, at| puts "  #{name}: #{at.map { |line| line.split("/lib/sigfactory/").last }.uniq.join(", ")}" } }
  end
end
