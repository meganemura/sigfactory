# What a settled send gives: each class sends the one name its caller spells,
# and that name changes what title answers. The send is written out as a call
# by that name, so each reader has to know the name behind a send. One copy of
# the fixture shop holds them all; ONLY=a,b keeps some, since one send that
# does not settle hides the others. No other class above defines title: a
# family of two types is left untyped whatever the send gives.
APPLICATION = File.read(File.expand_path(File.join(ENV.fetch("SHOP_ROOT", "test/fixture/shop"), "config/application.rb")))
# LITERAL=1 writes the send in go itself, as an author would by hand: a row that
# is wrong there too is a name no reader knows, and one the rule now reaches.
GIVEN = {
  "control" => ["pass(:const_get, :HELD)", "self.class.public_send(name, value)", "t", :constant],
  "control_held" => ["pass(:instance_variable_get, :@held)", "send(name, value)", "t", :held],
  "control_had" => ["pass(:const_get, :Had)", "self.class.public_send(name, value)", "t", :included],
  "define" => ["pass(:define_method, :title)", "self.class.send(name, value) { 1 }", 1],
  "define_singleton" => ["pass(:define_singleton_method, :title)", "send(name, value) { 1 }", 1],
  "redefine" => ["pass(:redefine_method, :title)", "self.class.send(name, value) { 1 }", 1],
  "alias" => ["pass(:alias_method, :title)", "self.class.send(name, value, :other)", 1],
  "prepend" => ["pass(:prepend, Changed)", "self.class.send(name, value)", 1],
  "include" => ["pass(:include, Changed)", "self.class.send(name, value)", 1, :included],
  "extend" => ["pass(:extend, Changed)", "send(name, value)", 1],
  "attr" => ["pass(:attr_reader, :title)", "self.class.send(name, value)", nil],
  "accessor" => ["pass(:attr_accessor, :title)", "self.class.send(name, value)", nil],
  "class_attribute" => ["pass(:class_attribute, :title)", "self.class.send(name, value)", nil],
  "delegate" => ["pass(:delegate, :title)", "self.class.send(name, value, to: :helper)", 1],
  "set" => ["pass(:instance_variable_set, 1)", "send(name, :@held, value)", 1, :held],
  "drop" => ["pass(:remove_instance_variable, :@held)", "send(name, value)", nil, :held],
  "const" => ["pass(:const_set, 1)", "self.class.send(name, :HELD, value)", 1, :constant],
  "load" => ["pass(:load, Rails.root.join(\"lib/patches/NAME.txt\").to_s)", "Kernel.send(name, value)", 1, :file],
  "require" => ["pass(:require, Rails.root.join(\"lib/patches/NAME.txt\").to_s)", "Kernel.send(name, value)", 1, :file_rb],
  "try" => ["pass(:try, :title)", "self.class.send(name, :attr_reader, value)", nil],
  "macro" => ["pass(:has_note, :title)", "self.class.send(name, value)", 1],
  "class_exec" => ["pass(:class_exec, :title)", "self.class.send(name, value) { |given| define_method(given) { 1 } }", 1],
  "tap_block" => ["pass(:tap, :title)", "self.class.send(name) { |on| on.define_method(value) { 1 } }", 1]
}.freeze
PICKED = ENV["ONLY"] ? GIVEN.slice(*ENV["ONLY"].split(",")) : GIVEN
FILES = PICKED.to_h do |key, (go, send, _, kind)|
  own = "Sent#{key.split("_").map(&:capitalize).join}Note"
  title = case kind
          when :held then "@held"
          when :constant then "HELD"
          else "\"t\""
          end
  text = <<~TEXT
    class #{own}Help
      def title = 1
    end

    class #{own}
      module Changed
        def title = 1
      end
    #{"  module Had\n    def title = \"t\"\n  end\n  include Had\n" if kind == :included}#{"  HELD = \"t\"\n" if kind == :constant}#{"  def initialize\n    @held = \"t\"\n  end\n" if kind == :held}
      def self.has_note(name)
        class_eval "def \#{name} = 1"
      end

      has_note :body

      def go = #{go.sub("NAME", key)}
    #{"\n  def title = #{title}\n" unless kind == :included}
      def other = 1

      def helper = #{own}Help.new

      def label = title

      private

      def pass(name, value)
        #{send}
      end
    end
  TEXT
  if ENV["LITERAL"]
    given, value = go.match(/\Apass\((:\w+), (.*)\)\z/).captures
    text = text.sub(/^  def go = .*$/) { "  def go = #{send.sub("name", given).gsub(/\bvalue\b/, value.sub("NAME", key))}" }.sub(/^  private\n.*?^  end\n/m, "")
  end
  ["app/models/sent_#{key}_note.rb", text.gsub(/\bpass\b/, "pass_#{key}").gsub(/\bhas_note\b/, "has_note_#{key}")]
end
PATCHES = PICKED.select { |_, row| row[3].to_s.start_with?("file") }.to_h do |key, row|
  ["lib/patches/#{key}.#{row[3] == :file_rb ? "rb" : "txt"}", "class Sent#{key.capitalize}Note\n  def title = 1\nend\n"]
end
FILES.each_value { _1.sub!("lib/patches/require.txt", "lib/patches/require.rb") }
SHOP = {
  "write" => { "config/application.rb" => APPLICATION.sub(/^    config\.to_prepare do\n.*?^    end\n/m, "") }.merge(FILES, PATCHES)
}.freeze
CASES = PICKED.map do |key, row|
  [key, nil, row[2].inspect, "Sent#{key.split("_").map(&:capitalize).join}Note##{ENV.fetch("READ", "label")}"]
end.freeze
# In a booted copy: what label answers after go.
if ENV["RUN"]
  PICKED.each_key do |key|
    note = Object.const_get("Sent#{key.split("_").map(&:capitalize).join}Note").new
    before = note.label
    note.go
    puts "#{key} #{before.inspect} -> #{note.label.inspect}"
  rescue StandardError => e
    puts "#{key} #{e.class} #{e.message[0, 90]}"
  end
end
