load File.join(ENV.fetch("FORMS"), "forms.rb")
made = FORMS.each_with_index.map { |(name, form), i| [name, i + 1, *form.(i + 1)] }
SHOP = { "config" => "Sigfactory.infer_types = true\n", "write" => made.map { _1[2] }.reduce({}, :merge) }.freeze
CASES = made.map { |name, n, _, _, given| [name, nil, name.include?("control") ? "\"a\"" : ":odd", "Desk#{n}#self.#{given || "give#{n}"}(text)"] }.freeze
