# frozen_string_literal: true

require "test_helper"

# A Pathname where Ruby asks for the path of what it is given, as in the line
# that loads `spec/support` in many test helpers. The signatures of these
# methods name a String. Each line of TAKEN runs on Ruby 3.4 and 4.0, and
# each of REFUSED raises there or stands for a mistake.
class GivenPathsTest < Minitest::Test
  TAKEN = <<~'RUBY'
    Rails.root.glob("spec/support/**/*.rb").each { |file| require file }
    Rails.root.glob("spec/support/**/*.rb").sort.each { |file| load file }
    require Rails.root.join("lib/labels")
    require_relative Rails.root.join("lib/labels")
    Kernel.load(Rails.root.join("lib/labels.rb"))
    JSON.load_file(Rails.root.join("labels.json"))
    system("ls", chdir: Rails.root)
    Logger.new(Rails.root.join("log/labels.log"))
    Digest::SHA256.file(Rails.root.join("labels.json"))
    Tempfile.create("label", Rails.root.join("tmp")) { |file| file.path }
  RUBY

  REFUSED = <<~'RUBY'
    system(Rails.root.join("bin/labels"))
    system("ls", Rails.root.join("lib"))
    fetch(Rails.root.join("labels"))
    "labels".include?(Rails.root)
    require Rails.root.joni("lib/labels")
    "labels".start_with?(Rails.root)
  RUBY

  def test_a_path_that_ruby_takes_is_not_refused
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      lines = (TAKEN + REFUSED).lines(chomp: true)
      Probe.write(dir, "app/services/labels.rb", "class Labels\n#{lines.each_with_index.map { |line, at| "  def m#{at} = (#{line})\n" }.join}end\n")
      # A method of the application that takes a String.
      Probe.write(dir, "sig/labels.rbs", "class Labels\n  def fetch: (String name) -> String\nend\n")
      assert_equal 0, Shop.sigfactory(dir, "facts").first
      Shop.sigfactory(dir, "rbs")
      out = Shop.sigfactory(dir, "check", "--no-baseline")[1]
      refused = out.lines.grep(%r{\Aapp/services/labels\.rb}).map { _1[/:(\d+):/, 1].to_i - 2 }.uniq
      assert_equal (TAKEN.lines.size...lines.size).to_a, refused, out
    end
  end
end
