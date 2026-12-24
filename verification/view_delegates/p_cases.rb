load File.join(ENV.fetch("FORMS"), "forms.rb")
ONLY = ENV.fetch("ONLY")
whole = FORMS.keys.select { |name| name.sub(/ \w+\z/, "") == ONLY || name == ONLY }
SHOP = { "config" => "Sigfactory.infer_types = true\n", "write" => FORMS.fetch(whole.first).first, "insert" => INSERT }.freeze
CASES = whole.map { |name| [name, nil, ":odd", FORMS.fetch(name)[1]] }.freeze
