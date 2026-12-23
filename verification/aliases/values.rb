# frozen_string_literal: true

# Runs each form of shop_cases.rb in the booted shop and prints the value:
#   bin/rails runner verification/aliases/values.rb
load File.join(__dir__, ENV.fetch("FILE", "shop_cases.rb"))
$stdout.sync = true
FORMS.each do |name, (files, run, value, _)|
  Process.wait(fork do
    files.each { |path, text| eval(text, TOPLEVEL_BINDING, path) }
    given = eval(run, TOPLEVEL_BINDING).inspect
    puts "#{given == value ? "as said" : "OTHER"} #{name}: #{given}"
  rescue StandardError, ScriptError => error
    puts "#{name}: #{error.class} #{error.message[0, 200]}"
  end)
end
