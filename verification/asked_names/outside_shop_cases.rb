# frozen_string_literal: true

# A file that the check does not read calls a private writer, or builds an object. One class per form.
W = ->(name) { w = "held_#{name.downcase}"; "class #{name}\n  def one\n    self.#{w} = 1\n  end\n\n  private\n\n  def #{w}=(item)\n    @kept = item\n  end\nend\n" }
B = ->(name) { "class #{name}\n  def initialize(item)\n    @kept = item\n  end\n\n  def kept = @kept\n  def self.one = new(1)\nend\n" }
w = %w[Fc00 Fc02 Fc03 Fc04 Fc05 Fc06 Fc07 Fc08 Fc09 Fc10 Fc11]
b = %w[Fc20 Fc21 Fc22 Fc23 Fc24 Fc25 Fc26 Fc27 Fc28 Fc29 Fc30]
FORMS = w.to_h { [_1, W.(_1)] }.merge(b.to_h { [_1, B.(_1)] }).merge(
  "Fc13" => "class Fc13\n  def one = größe(1)\n\n  private\n\n  def größe(item)\n    @kept = item\n  end\nend\n",
  "Fc14" => "class Fc14\n  def one\n    self.größe = 1\n  end\n\n  private\n\n  def größe=(item)\n    @kept = item\n  end\nend\n"
)
SHOP = { "write" => FORMS.to_h { |name, text| ["app/models/#{name.downcase}.rb", text] }.merge(
  "lib/tasks/a.rake" => "task a: :environment do\n  Fc02.new.instance_eval { self.held_fc02 ||= :odd }\nend\n",
  "app/views/orders/odd.html.erb" => "<% @o.instance_eval { self.held_fc03 = :odd } %>\n<p>x</p>\n",
  "lib/odd_four.rb" => "module OddFour\n  def self.go(o) = o.instance_eval { self.held_fc04, y = :odd, 1 }\nend\n",
  "config/initializers/odd_five.rb" => "ODD_FIVE = ->(o) { o.instance_eval(\"self.held_fc05 = :odd\") }\n",
  "config/recurring.yml" => "production:\n  six:\n    command: \"Fc06.new.instance_eval { self.held_fc06 = :odd }\"\n    schedule: every hour\n  twenty:\n    command: \"Fc20.new(:odd)\"\n    schedule: every hour\n",
  "bin/odd_seven" => "#!/bin/sh\nbin/rails runner 'Order.first.instance_eval { self.held_fc07 = :odd }; Fc21.new(:odd)'\n",
  "Procfile" => "web: bin/rails server\nodd: bin/rails runner 'Fc08.new.instance_eval { self.held_fc08 = :odd }; Fc22.new(:odd)'\n",
  "lib/odd_nine.rules" => "Order.first.instance_eval { self.held_fc09 = :odd }\nFc23.new(:odd)\n",
  "app/views/orders/odd.json.jbuilder" => "json.a @o.instance_eval { self.held_fc10 = :odd }\n",
  "config/odd_eleven.yml" => "a: <%= Order.new.instance_eval { self.held_fc11 = :odd } %>\nb: <%= Fc24.new(:odd).kept %>\n",
  "test/fixtures/odds.yml" => "a:\n  name: <%= Fc25.new(:odd).kept %>\n",
  "lib/tasks/b.rake" => "task b: :environment do\n  Fc13.new.instance_eval { größe(:odd) }\n  Fc14.new.instance_eval { self.größe = :odd }\nend\n",
  "lib/odd_sub.rb" => "class OddSub < Fc26\n  def initialize(item) = super(:odd)\nend\n",
  "Makefile" => "odd:\n\tbin/rails runner 'Fc27.new(:odd)'\n",
  "config/crontab" => "0 * * * * cd /app && bin/rails runner 'Fc28.new(:odd)'\n",
  ".github/workflows/odd.yml" => "jobs:\n  a:\n    steps:\n      - run: bin/rails runner 'Fc29.new(:odd)'\n",
  "app/views/orders/odd.text.erb" => "<%= Fc30.new(:odd).kept %>\n"
) }.freeze
CASES = FORMS.map { |name, text| [name, nil, %w[Fc00].include?(name) ? "1" : ":odd", text.include?("def self.one") ? "#{name}#kept" : text.include?("größe=") ? "#{name}#größe=" : text.include?("größe") ? "#{name}#größe" : "#{name}#held_#{name.downcase}="] }
