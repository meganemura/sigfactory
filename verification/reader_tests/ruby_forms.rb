# Code where a test that speaks of a reader came first and the read after it
# is nil all the same. Each row is one def of a real Active Record model, run
# on a record whose reader holds a value unless the row says otherwise, and
# prints what the read gave. A row that prints nil is one where leaving the
# finding out would hide a real one.
#
#   GEM_PATH=<gems with activerecord and sqlite3> ruby ruby_forms.rb
require "active_record"
require "logger"
ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
ActiveRecord::Schema.verbose = false
ActiveRecord::Schema.define do
  create_table(:users) { |t| t.string :name }
  create_table(:hats) { |t| t.integer :user_id; t.string :name; t.integer :size; t.boolean :worn }
  create_table(:pins) { |t| t.integer :hat_id; t.datetime :fixed_at; t.string :note; t.integer :state; t.string :kind; t.boolean :on }
end
class User < ActiveRecord::Base; has_many :hats; end
class Hat < ActiveRecord::Base
  belongs_to :user, optional: true
  has_one :pin
  def drop! = (pin.hat = nil; true)
  def leave(pin) = (pin.hat = nil; true)
  def tidy = pin.update!(hat: nil)
end
class Pin < ActiveRecord::Base
  belongs_to :hat, optional: true
  def fixed? = fixed_at.present?
  def fixed_and_cleared? = fixed_at.present? && clear
  def clear = (self.fixed_at = nil; true)
  def later(&block) = (@later = block)
  def run_later = @later.call
end
ROWS = {}
def row(name, &body) = ROWS[name] = body
fresh = -> { hat = Hat.create!(name: "h", size: 3, worn: true); pin = Pin.create!(hat: hat, fixed_at: Time.now, note: "n", state: 1, on: true); hat.association(:pin).target = pin; pin }

# The call in the test changes the reader.
row("test: hat&.drop!, the inverse record writes the reader") { return :out unless hat&.drop!; hat }
row("test: hat&.leave(self), self handed on") { return :out unless hat&.leave(self); hat }
row("test: hat&.tidy, update! through the has_one") { return :out unless hat&.tidy; hat }
row("test: P whose body clears after its own test") { return :out unless fixed_and_cleared?; fixed_at }
row("test: a conjunction with a change on its right") { return :out unless fixed_at.present? && clear; fixed_at }

# The way to the read does not pass the test.
row("raise unless, rescued before the read") { self.hat = nil; begin; raise "x" unless hat&.name; rescue; end; hat }
row("return unless, the read in ensure") { self.hat = nil; got = :none; -> { begin; return unless hat&.name; ensure; got = hat; end }.call; got }
row("return unless inside a lambda") { self.hat = nil; -> { return unless hat&.name }.call; hat }
row("return unless inside a block that never runs") { self.hat = nil; [].each { return :out unless hat&.name }; hat }
row("return unless on one branch") { self.hat = nil; if note == "other" then return :out unless hat&.name end; hat }
row("break unless in a loop, the read after it") { self.hat = nil; loop { break unless hat&.name }; hat }

# The read runs later than its place.
row("the read in a block kept, the change after it") { return :out unless hat&.name; later { hat }; self.hat = nil; run_later }
row("the read in a block run on another object") { return :out unless hat&.name; Pin.new.instance_exec { hat } }

# The test is not what it looks like.
row("hat&.name.nil?, which nil answers") { self.hat = nil; return :out unless hat&.name.nil?; hat }
row("hat&.name == note, both nil") { self.hat = nil; self.note = nil; return :out unless hat&.name == note; hat }
row("(hat&.name or true)") { self.hat = nil; return :out unless hat&.name || true; hat }
row("a local of the reader's name") { self.fixed_at = nil; fixed_at = Time.now; return :out unless fixed_at.present?; self.fixed_at }

# Controls: the forms of the rule.
row("control: hat&.name") { return :out unless hat&.name; hat }
row("control: fixed?") { return :out unless fixed?; fixed_at }
row("control: the query method of a column, nil") { self.fixed_at = nil; fixed_at? ? fixed_at : :out }

puts "#{RUBY_DESCRIPTION}, Active Record #{ActiveRecord.version}"
ROWS.each do |name, body|
  Pin.define_method(:run_row, &body)
  got = begin fresh.call.run_row; rescue => e; "#{e.class}: #{e.message[0, 60]}"; end
  puts "#{got.nil? ? "NIL " : "    "} #{name.ljust(58)} #{got.is_a?(ActiveRecord::Base) ? got.class : got.inspect[0, 60]}"
end

# What `c?` says and what `c` gives, for each kind of column and value, and
# where the app writes the reader or the query method itself.
puts "\nquery methods: c? is true and c is nil"
values = { fixed_at: [nil, Time.now], note: [nil, "", " ", "0", "x"], state: [nil, 0, 1], on: [nil, false, true] }
bad = values.flat_map { |c, vs| vs.filter_map { |v| pin = Pin.new(c => v); "#{c}=#{v.inspect}" if pin.public_send("#{c}?") && pin.public_send(c).nil? } }
puts "  plain columns: #{bad.empty? ? "none" : bad.join(", ")}"
kinds = {
  "the reader overridden by the app" => Class.new(ActiveRecord::Base) { self.table_name = "pins"; def note = super.presence_in(%w[a b]) },
  "enum on the column, a value it does not name" => Class.new(ActiveRecord::Base) { self.table_name = "pins"; enum :state, { off: 0, up: 1 } },
  "a serialized column" => Class.new(ActiveRecord::Base) { self.table_name = "pins"; serialize :note, coder: JSON },
  "attribute with a type of the app" => Class.new(ActiveRecord::Base) { self.table_name = "pins"; attribute :note, Class.new(ActiveRecord::Type::String) { def deserialize(v) = v == "x" ? nil : v }.new },
}
ActiveRecord::Base.connection.execute("insert into pins (note, state) values ('\"x\"', 7), ('null', 0), ('x', 1)")
kinds.each do |name, k|
  bad = k.all.flat_map { |r| %w[note state].filter_map { |c| "#{c}=#{r.read_attribute_before_type_cast(c).inspect}" if (r.public_send("#{c}?") && r.public_send(c).nil?) rescue "#{c}: #{$!.class}" } }.uniq
  puts "  #{name}: #{bad.empty? ? "none" : bad.join(", ")}"
end
