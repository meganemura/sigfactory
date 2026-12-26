# frozen_string_literal: true

require "test_helper"

# PastColumns follows the columns through the texts of the migrations, and
# leaves out a refusal in one of them only where the column was there when
# the line runs. Each case that goes has one beside it that must stay.
class PastColumnsTest < Minitest::Test
  STEEP = Sigfactory::Diagnostic.new(
    path: "db/migrate/3_c.rb", line: 3, column: 4, severity: "error", id: "Ruby::UnresolvedOverloading",
    message: "Cannot find compatible overloading of method `where`", model: nil, kind: nil, name: nil, suggestion: nil, nil_read: nil
  )

  def migration(up, down = "")
    "class M < ActiveRecord::Migration[8.1]\n  def up\n#{up}\n  end\n  def down\n#{down}\n  end\nend\n"
  end

  # The use is on line 3, the first of `up`, unless line says another.
  def settle(diagnostic: STEEP, call: where("tracker"), **texts)
    names = { first: "db/migrate/1_a.rb", second: "db/migrate/2_b.rb", third: "db/migrate/3_c.rb", fourth: "db/migrate/4_d.rb" }
    files = { third: migration("use") }.merge(texts).to_h { |key, text| [names.fetch(key), text] }
    Sigfactory::PastColumns.new(files, Shop.facts) { files }.settle(diagnostic, call)
  end

  def keyword(name, type = "::String") = Sigfactory::Argument.new(keyword: name, symbol: nil, type: type, at: [3, 10], value_at: [3, 16], inside: [])
  def symbol(name) = Sigfactory::Argument.new(keyword: nil, symbol: name, type: "::Symbol", at: [3, 10], value_at: [3, 10], inside: [])
  def call(method, receiver, *arguments) = Sigfactory::Call.new(method: method, receiver: receiver, arguments: arguments)
  def where(*names) = call("where", "singleton(::Order)", *names.map { keyword(_1) })
  def reader(name, type = "::Order") = STEEP.with(id: "Ruby::NoMethod", message: "Type `#{type}` does not have method `#{name}`")

  ADD = "add_column :orders, :tracker, :string"
  REMOVE = "remove_column :orders, :tracker, :string"

  def test_a_column_is_there_between_the_migration_that_adds_it_and_the_one_that_removes_it
    assert_nil settle(first: migration(ADD), fourth: migration(REMOVE))
    refute_nil settle(first: migration(ADD), second: migration(REMOVE)), "it was gone before"
    refute_nil settle(fourth: migration(ADD)), "it came after"
    refute_nil settle, "no migration names it"
    refute_nil settle(first: migration(ADD), call: where("trackr")), "misspelled"
    refute_nil settle(first: migration(ADD.sub("orders", "customers"))), "another table's"
  end

  # Where old migrations were folded into the schema, none adds the column,
  # and the one that removes it says that it was there.
  def test_a_removal_says_that_the_column_was_there_before
    assert_nil settle(fourth: migration(REMOVE))
    assert_nil settle(third: migration("use\n#{REMOVE}"))
    assert_nil settle(third: migration("use\nrename_column :orders, :tracker, :token"))
    refute_nil settle(third: migration("use\nrename_column :orders, :token, :tracker")), "it comes below the line"
    refute_nil settle(fourth: migration("drop_table :orders")), "a dropped table does not name the column"
  end

  def test_the_lines_of_one_migration_run_in_order
    below = STEEP.with(line: 4)
    assert_nil settle(diagnostic: below, third: migration("#{ADD}\nuse\n#{REMOVE}"))
    refute_nil settle(diagnostic: below, third: migration("#{REMOVE}\nuse")), "it was removed on the line above"
    refute_nil settle(diagnostic: below, third: migration("rename_column :orders, :tracker, :token\nuse"))
    refute_nil settle(third: migration("use; #{REMOVE}")), "the same line does not say which runs first"
  end

  def test_the_way_down_starts_where_the_way_up_ended
    line = STEEP.with(line: 6)
    assert_nil settle(diagnostic: line, third: migration(ADD, "use\n#{REMOVE}"))
    refute_nil settle(diagnostic: line, first: migration(ADD), third: migration(REMOVE, "use\n#{ADD}")), "up removed it"
    assert_nil settle(diagnostic: line.with(line: 7), first: migration(ADD), third: migration(REMOVE, "#{ADD}\nuse"))
    assert_nil settle(first: migration(ADD, REMOVE)), "a removal in down does not run on the way up"

    reversible = "class M < ActiveRecord::Migration[8.1]\ndef change\nreversible do |way|\nway.up do\nuse\nend\nway.down do\nuse\nend\nend\n#{REMOVE}\nend\nend\n"
    assert_nil settle(diagnostic: STEEP.with(line: 5), third: reversible)
    refute_nil settle(diagnostic: STEEP.with(line: 8), third: reversible)
  end

  # An addition that a run may skip leaves open whether the column is there.
  def test_an_addition_that_may_not_run_shows_no_column
    ["#{ADD} if false", "unless column_exists?(:orders, :tracker)\n#{ADD}\nend", "return if ready?\n#{ADD}", "ready? && #{ADD.sub(" ", "(")})",
     "tables.each do |t|\nreturn unless t\nend\n#{ADD}", "[].each { |t| #{ADD} }", "later do\n#{ADD}\nend", "[:orders].each { |t| next if ready?; add_column t, :tracker, :string }",
     "begin\n#{ADD}\nrescue StandardError\nend", "job = -> { #{ADD} }", "other.#{ADD}", "create_table :orders, if_not_exists: true do |t|\nt.string :tracker\nend",
     "create_table :orders do |t|\nt.string :tracker if ready?\nend", "execute \"ALTER TABLE orders ADD tracker text\""].each do |text|
      refute_nil settle(first: migration(text)), text
    end
    refute_nil settle(diagnostic: STEEP.with(line: 4), third: migration("#{ADD} if false\nuse"))
    refute_nil settle(first: "class M < ActiveRecord::Migration[8.1]\ndef add\n#{ADD}\nend\nend\n"), "a method that nothing may call"
  end

  # `up` on anything but what the reversible gave may ignore its block, and
  # a statement the file defines does what its own def does.
  def test_a_way_is_one_only_on_what_the_reversible_gave
    gate = "gate = Struct.new(:up).new(false)\n"
    ["#{gate}gate.up { #{ADD} }", "#{gate}reversible do |way|\ngate.up { #{ADD} }\nend", "reversible do |way|\nway = Struct.new(:up).new(false)\nway.up { #{ADD} }\nend",
     "reversible do |way|\nsay_with_time(\"add\") { |_, way| way.up { #{ADD} } }\nend", "reversible do |way|\nsay_with_time(\"add\") { |_; way| way.up { #{ADD} } }\nend",
     "reversible do |way|\nway.define_singleton_method(:up) { nil }\nway.up { #{ADD} }\nend", "reversible do |way|\nspoil(way)\nway.up { #{ADD} }\nend",
     "reversible do |way|\nkept = [way]\nkept.first.stop\nway.up { #{ADD} }\nend", "reversible do |way|\nspoil(binding)\nway.up { #{ADD} }\nend", "other.reversible do |way|\nway.up { #{ADD} }\nend", "change_table :orders do |t|\nt = other\nt.string :tracker\nend"].each do |text|
      refute_nil settle(first: migration(text)), text
    end
    refute_nil settle(first: migration(ADD), second: migration("#{gate}gate.down { #{REMOVE} }")), "it may run on the way up"
    refute_nil settle(first: "class M < ActiveRecord::Migration[8.1]\ndef add_column(*) = nil\ndef up\n#{ADD}\nend\nend\n")
    assert_nil settle(first: migration(ADD), second: migration("reversible do |way|\nway.down { #{REMOVE} }\nend"))
  end

  def test_an_addition_that_may_not_run_takes_no_column_away
    assert_nil settle(first: migration(ADD), second: migration("#{ADD} unless ready?"))
    assert_nil settle(first: migration("#{ADD}\nreturn if ready?\nuse"))
    assert_nil settle(first: migration("say_with_time(\"add\") do\n#{ADD}\nend"))
    assert_nil settle(first: migration("reversible do |way|\nway.up { #{ADD} }\nend"))
    assert_nil settle(first: migration("#{ADD}, if_not_exists: true"))
  end

  # A removal shows that the column was there before it only where it would
  # fail without the column, and nothing between may have added it.
  def test_a_removal_that_may_not_run_shows_no_column
    ["#{REMOVE}, if_exists: true", "#{REMOVE}, **options", "#{REMOVE} if column_exists?(:orders, :tracker)", "return if ready?\n#{REMOVE}"].each do |text|
      refute_nil settle(fourth: migration(text)), text
      refute_nil settle(first: migration(ADD), second: migration(text)), "gone: #{text}"
    end
    refute_nil settle(third: migration("use\n#{ADD} if ready?\n#{REMOVE}"))
    refute_nil settle(third: migration("use\nexecute sql\n#{REMOVE}"))
    refute_nil settle(third: migration("use\nadd_column :orders, name, :string\n#{REMOVE}"))
  end

  def test_what_another_method_of_the_file_does_settles_nothing
    text = "class M < ActiveRecord::Migration[8.1]\ndef up\nuse\nend\ndef clean\n#{REMOVE}\nend\nend\n"
    refute_nil settle(first: migration(ADD), third: text)
  end

  def test_the_statements_that_add_a_column
    ["create_table :orders do |t|\nt.string :other, :tracker\nend",
     "create_table \"orders\" do |t|\nt.column :tracker, :string\nend",
     "change_table :orders do |t|\nt.string :tracker\nend",
     "change_table :orders do |t|\nt.rename :token, :tracker\nend",
     "add_columns :orders, :other, :tracker, type: :string",
     "add_column Order.table_name, :tracker, :string",
     "change_column :orders, :tracker, :string",
     "rename_column :orders, :token, :tracker",
     "[Customer, Order].each do |model|\nadd_column model.table_name, :tracker, :string\nend",
     "%i[customers orders].each { |table| add_column table, :tracker, :string }"].each do |text|
      assert_nil settle(first: migration(text)), text
    end
    ["create_table :orders do |t|\nt.index :tracker\nend",
     "add_column :orders, :kind, :tracker",
     "add_column table, :tracker, :string",
     "[Customer, other].each { |model| add_column model.table_name, :tracker, :string }",
     "[Customer].each { |model| add_column model.table_name, :tracker, :string }",
     "%i[orders].each { |table| [1].each { |table| add_column table, :tracker, :string } }",
     "revert { add_column :orders, :tracker, :string }"].each do |text|
      refute_nil settle(first: migration(text)), text
    end
    assert_nil settle(first: migration("add_reference :orders, :shop, polymorphic: true"), call: where("shop_id", "shop_type"))
    assert_nil settle(first: migration("change_table(:orders) { |t| t.belongs_to :shop }"), call: where("shop_id"))
    refute_nil settle(first: migration("add_reference :orders, :shop"), call: where("shop"))
  end

  def test_the_statements_that_take_a_column_away
    ["remove_columns :orders, :other, :tracker",
     "remove_columns :orders, *names",
     "remove_column table, :tracker",
     "remove_column :orders, name",
     "change_table :orders do |t|\nt.remove :tracker\nend",
     "change_table :orders do |t|\nt.rename :tracker, :token\nend",
     "drop_table :orders",
     "drop_table :customers, :orders, if_exists: true",
     "drop_table table",
     "rename_table :orders, :old_orders",
     "rename_table :old_orders, :orders",
     "revert AddTracker",
     "execute \"ALTER TABLE orders DROP COLUMN tracker\"",
     "execute \"ALTER TABLE \#{table} RENAME \#{name} TO other\"",
     "connection.execute(\"alter table orders drop \" + name)"].each do |text|
      refute_nil settle(first: migration(ADD), second: migration(text)), text
    end
    ["remove_column :orders, :other, :tracker",
     "remove_column :customers, :tracker",
     "drop_table :customers",
     "execute \"ALTER TABLE orders DROP COLUMN other\"",
     "execute \"UPDATE orders SET tracker = 1\""].each do |text|
      assert_nil settle(first: migration(ADD), second: migration(text)), text
    end
  end

  def test_only_a_file_that_defines_a_migration_has_past_columns
    texts = { "db/migrate/1_a.rb" => migration(ADD), "db/seeds.rb" => "\n\nuse\n", "app/models/order.rb" => "class Order\ndef x\nuse\nend\nend\n" }
    past = Sigfactory::PastColumns.new(texts, Shop.facts) { texts }
    %w[db/seeds.rb app/models/order.rb].each do |path|
      diagnostic = STEEP.with(path: path)
      assert_equal [diagnostic, where("tracker")], past.settle(diagnostic, where("tracker"))
    end
  end

  # What else is wrong with the call stays, in the words of the rest.
  def test_the_rest_of_the_call_stays_refused
    _, left = settle(first: migration(ADD), call: where("tracker", "statsu"))
    assert_equal ["statsu"], left.arguments.map(&:keyword)
    wrong = call("where", "singleton(::Order)", keyword("tracker"), keyword("total", "::Customer"), keyword("status", "::Customer"))
    _, left = settle(first: migration(ADD), call: wrong)
    assert_equal ["total"], left.arguments.map(&:keyword)
    count = STEEP.with(id: "Ruby::UnexpectedPositionalArgument")
    assert_equal [count, where("tracker")], settle(diagnostic: count, first: migration(ADD))
  end

  def test_a_symbol_names_a_column_as_a_keyword_does
    update = call("update_column", "::Order", symbol("tracker"))
    assert_nil settle(first: migration(MADE), call: update)
    refute_nil settle(first: migration(MADE), call: update.with(arguments: [symbol("trackr")]))
    both = update.with(receiver: "(::Order | ::Customer)")
    refute_nil settle(first: migration(MADE), call: both), "a customer never had it"
    assert_nil settle(first: migration("#{MADE}\n#{MADE.sub("orders", "customers")}"), call: both)
  end

  MADE = "create_table :orders do |t|\nt.string :tracker\nend"

  def test_a_reader_and_a_writer_of_a_past_column
    %w[tracker tracker=].each { |name| assert_nil settle(first: migration(MADE), diagnostic: reader(name), call: nil), name }
    refute_nil settle(first: migration(MADE), diagnostic: reader("trackr"), call: nil)
    refute_nil settle(first: migration(MADE), diagnostic: reader("tracker", "(::Order | nil)"), call: nil), "nil has none"
    refute_nil settle(first: migration(MADE), diagnostic: reader("tracker", "singleton(::Order)"), call: nil), "a class has none"
    refute_nil settle(first: migration(MADE), diagnostic: reader("recount!"), call: nil), "a method that is gone"
  end

  # A model keeps the columns that it read first, so it may not know one that
  # a statement put into a table that was there: a query of the column works,
  # and a reader, a writer, or an attribute raises.
  def test_a_model_may_not_know_a_column_that_came_later
    read = ->(**texts) { settle(diagnostic: reader("tracker"), call: nil, **texts) }
    plain = "create_table :orders do |t|\nt.string :token\nend"
    [{ first: migration(ADD) }, { first: migration("#{plain}\n#{ADD}") }, { first: migration(plain), second: migration(ADD) }, { third: migration("use\n").sub("def up\n", "def up\n#{ADD}\n") },
     { first: migration("#{ADD} if ready?"), second: migration("change_column :orders, :tracker, :text") },
     { first: migration("change_table :orders do |t|\nt.string :tracker\nend") }, { first: migration("rename_column :orders, :token, :tracker") },
     { first: migration(plain), second: migration("drop_table :orders\n#{MADE}") }, { first: migration(plain), second: migration(MADE.sub(" do", ", force: true do")) },
     { first: migration(MADE.sub(" do", ", force: true do")) }, { first: migration(MADE.sub(" do", ", **options do")) }, { first: migration(plain.sub("orders", "old")), second: migration("rename_table :old, :orders\n#{ADD}") },
     { first: migration("#{MADE}\n#{REMOVE}"), second: migration(ADD) }, { first: migration(MADE.sub("tracker", "tracker if ready?")), second: migration(ADD) },
     { first: migration("change_column :orders, :tracker, :text if ready?"), second: migration(ADD) }].each do |texts|
      below = texts.key?(:third) ? STEEP.with(line: 4) : STEEP
      line = below.line
      refute_nil settle(diagnostic: reader("tracker").with(line: line), call: nil, **texts), texts.inspect
      refute_nil settle(diagnostic: below, call: call("update_column", "::Order", symbol("tracker")), **texts), texts.inspect
      refute_nil settle(diagnostic: below, call: call("new", "singleton(::Order)", keyword("tracker")), **texts), texts.inspect
    end
    assert_nil settle(first: migration("#{plain}\n#{ADD}")), "a query asks the database"

    [{ fourth: migration(REMOVE) }, { first: migration("change_column :orders, :tracker, :text") }, { first: migration(MADE), second: migration("change_column_null :orders, :tracker, true") },
     { first: migration(plain.sub("orders", "customers")), second: migration(MADE) }].each { |texts| assert_nil read.(**texts), texts.inspect }
  end

  def test_a_list_that_hides_columns_leaves_every_reader_refused
    texts = { "db/migrate/1_a.rb" => migration(MADE), "db/migrate/3_c.rb" => migration("use") }
    settled = ->(text) { Sigfactory::PastColumns.new(texts, Shop.facts) { texts.merge("config/initializers/hide.rb" => text) }.settle(reader("tracker"), nil) }
    assert_nil settled.("class Order; end")
    refute_nil settled.("class Order\nself.ignored_columns += OLD\nend")
    refute_nil settled.("class Order\nself.only_columns = %w[id]\nend")
  end
end
