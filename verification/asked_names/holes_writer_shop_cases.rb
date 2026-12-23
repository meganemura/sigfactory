# frozen_string_literal: true

# The writers of strings_shop_b_cases.rb that stay typed on the head.
text = File.read(File.join(__dir__, "strings_shop_b_cases.rb")) 
holder = Module.new
holder.module_eval(text)
wanted = %w[Fb00 Fb17 Fb18 Fb19 Fb24 Fb25 Fb27 Fb29 Fb38 Fb39 Fb42 Fb44]
SHOP = { "write" => holder::FORMS.slice(*wanted).to_h { |name, code| ["app/models/#{name.downcase}.rb", code] } }.freeze
CASES = holder::CASES.select { wanted.include?(_1[0]) }.freeze
