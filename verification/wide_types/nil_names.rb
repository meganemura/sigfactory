# frozen_string_literal: true

# Renames Owner#motto to slogan with tydy where the call `shelf.owner.motto`
# has a receiver that may be nil, in projects whose nil answers something,
# and compares what the call gives on nil before and after.
#
#   bundle exec ruby nil_names.rb TYDY_CHECKOUT   (a bundle with Steep)
require "fileutils"
require "open3"
require "tmpdir"

TYDY = File.expand_path(ARGV.fetch(0))
CASES = {
  "nil answers nothing" => {},
  "def motto on NilClass" => { "lib/quiet.rb" => "class NilClass\n  def motto = \"none\"\nend\n" },
  "def motto on NilClass, unchecked file" => { "script/quiet.rb" => "class NilClass\n  def motto = \"none\"\nend\n" },
  "def motto on Object" => { "lib/quiet.rb" => "class Object\n  def motto = \"any\"\nend\n" },
  "def slogan on NilClass" => { "lib/quiet.rb" => "class NilClass\n  def slogan = \"none\"\nend\n" },
  "method_missing that gives nil" => { "lib/quiet.rb" => "class NilClass\n  def method_missing(*) = self\nend\n" },
  "method_missing that knows the name" => { "lib/quiet.rb" => "class NilClass\n  def method_missing(name, *) = name == :motto ? \"none\" : super\n  def respond_to_missing?(*) = true\nend\n" },
  "define_method in a loop, mixed into NilClass" => { "lib/quiet.rb" => "module Quiet\n  %w[motto name].each { |n| define_method(n) { nil } }\nend\nNilClass.include(Quiet)\n" }
}.freeze
SHELF = {
  "Steepfile" => "target :app do\n  check \"lib\"\n  signature \"sig\"\nend\n",
  "lib/shelf.rb" => "class Owner\n  def motto = \"owner\"\nend\n\nclass Shelf\n  def owner = rand > 0.5 ? Owner.new : nil\nend\n\nclass Window\n  def show(shelf) = shelf.owner.motto\nend\n",
  "sig/shelf.rbs" => "class Owner\n  def motto: () -> String\nend\n\nclass Shelf\n  def owner: () -> Owner?\nend\n\nclass Window\n  def show: (Shelf) -> String\nend\n"
}.freeze

def on_nil(dir)
  code = 'Dir["{lib,script}/*.rb"].sort.each { load "./#{_1}" }; class Shelf; def owner = nil; end; print((Window.new.show(Shelf.new).inspect rescue $!.class))'
  Open3.capture2("ruby", "-W0", "-e", code, chdir: dir).first
end

rows = CASES.map do |name, files|
  Thread.new do
    Dir.mktmpdir do |dir|
      SHELF.merge(files).each { |path, text| FileUtils.mkdir_p(File.dirname("#{dir}/#{path}")); File.write("#{dir}/#{path}", text) }
      system("git", "init", "-q", dir)
      system("git", "-C", dir, "add", "-A")
      before = on_nil(dir)
      out, = Open3.capture2e("bundle", "exec", "ruby", "-I#{TYDY}/lib", "#{TYDY}/exe/tydy", "rename", "Owner#motto", "slogan", "--checker", "steep", "--write", chdir: dir)
      written = File.read("#{dir}/lib/shelf.rb").include?("owner.slogan")
      after = on_nil(dir)
      verdict = written ? (before == after ? "same   " : "CHANGED") : "refused"
      said = out.lines.count { _1.include?("\"assumption\"") }
      "#{verdict} #{name}: nil gave #{before}, then #{after}#{", #{said} assumption" if said.positive? && written}"
    end
  end
end
puts rows.map(&:value)
