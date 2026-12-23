# frozen_string_literal: true

# A writer that a class in a string overrides and hands on with super.
text = File.read(File.join(__dir__, "strings_shop_b_cases.rb")) 
holder = Module.new
holder.module_eval(text)
wanted = %w[Fb00 Fb42 Fb44]
SHOP = { "write" => holder::FORMS.slice(*wanted).to_h { |name, code| ["app/models/#{name.downcase}.rb", code] } }.freeze
CASES = holder::CASES.select { wanted.include?(_1[0]) }.freeze
