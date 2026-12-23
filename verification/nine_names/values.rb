# frozen_string_literal: true

# What Ruby gives for each form of shop_cases.rb, each in a process of its
# own. Run it in a booted app: `bin/rails runner values.rb`.
require "ostruct"
load File.join(__dir__, ENV.fetch("FILE", "shop_cases.rb"))
FORMS.each do |name, files, body, value, expected|
  Process.wait(fork do
    files.each do |path, text|
      if path.start_with?("script/")
        File.write("script/crate.rb", text)
      elsif path.start_with?("app/models/")
        eval(text, TOPLEVEL_BINDING) # rubocop:disable Security/Eval
      end
    end
    Crate.prepend(CrateFront) if defined?(CrateFront)
    eval("class CrateReader; def held(x) = #{body}; end", TOPLEVEL_BINDING) # rubocop:disable Security/Eval
    given = eval(value, TOPLEVEL_BINDING) # rubocop:disable Security/Eval
    puts "#{name} | #{CrateReader.new.held(given).inspect[0, 40]} | #{expected}"
  rescue Exception => e # rubocop:disable Lint/RescueException
    puts "#{name} | raises #{e.class} #{e.message[0, 80]}"
  end)
end
