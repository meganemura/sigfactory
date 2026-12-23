# frozen_string_literal: true

# Runs each form of shop_cases.rb in the booted shop and prints what the
# private method was given:
#   bin/rails runner verification/seen_callers/values.rb
# FILE=direct_shop_cases.rb runs the forms of that file.
require "forwardable"
require "active_support/test_case"
load File.join(__dir__, ENV.fetch("FILE", "shop_cases.rb"))
$stdout.sync = true
FORMS.each do |name, files|
  Process.wait(fork do
    files.each { |path, text| eval(text, TOPLEVEL_BINDING, path) }
    puts "#{name}: #{eval(RUNS.fetch(name), TOPLEVEL_BINDING).kept.inspect}"
  rescue Minitest::Assertion, StandardError => error
    puts "#{name}: #{error.class} #{error.message[0, 200]}"
  end)
end
