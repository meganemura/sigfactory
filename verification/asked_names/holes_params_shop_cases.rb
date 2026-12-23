# frozen_string_literal: true

# Templates and instruction sequences: the result is untyped, the parameter stays typed (read with shoprows.rb).
text = File.read(File.join(__dir__, "strings_shop_b_cases.rb")) 
holder = Module.new
holder.module_eval(text)
wanted = %w[Fb00 Fb01 Fb20 Fb34 Fb35 Fb36]
SHOP = { "write" => holder::FORMS.slice(*wanted).to_h { |name, code| ["app/models/#{name.downcase}.rb", code] } }.freeze
CASES = holder::CASES.select { wanted.include?(_1[0]) }.freeze
