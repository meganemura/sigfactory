# A column set to nil by its name after a save: does the checker keep its line where Ruby raises?
ok = "note: \"a\", customer: Customer.first || Customer.create!(name: \"a\", email: \"a@example.com\")"
ways = { "control" => "1", "index" => "O[:created_at] = nil", "write_attribute" => "O.write_attribute(:created_at, nil)", "handed" => "zclear(O)", "listed" => "[O].each { |o| o[:created_at] = nil }", "assign" => "O.assign_attributes(\"created_at\" => nil)", "update_columns" => "O.attributes = { created_at: nil }" }
text = %w[order @order].flat_map { |v| ways.map { |n, w| "  def m_#{v.delete("@") == v ? "local" : "ivar"}_#{n}\n    #{v} = Order.new(#{ok})\n    if #{v}.save\n      #{w.gsub(/\bO\b/, v)}\n      #{v}.created_at.to_date\n    end\n  end\n" } }.join
[["index", { "app/services/qq.rb" => "class Qq\n#{text}  def zclear(o) = o[:created_at] = nil\nend\n" }, "Qq"]]
