# frozen_string_literal: true

# Plain projects, in the form of bin/probe. ONLY names some forms.
# A variable that starts as nil, that each write in the texts gives a value,
# and that a call after the test makes nil in a way no write node shows.
desk = ->(call, more = "", beside = "", above = "") do
  "#{above}class Desk#{" < Above" if above.include?("Above")}\n  def fill = @name = \"a\"\n\n  def after\n    return \"b\" unless @name\n\n    #{call}\n    @name\n  end\n#{more}end\n#{beside}"
end
clear = "  def clear = "
go = "d = Desk.new; d.fill; d.after"
FORMS = {
  "right" => [desk.("yield if block_given?"), go],
  "right_call" => [desk.("clear", "#{clear}puts\n"), go],
  "write" => [desk.("clear", "#{clear}@name = nil\n"), go],
  "write_beside" => [desk.("clear", "", "class Desk\n#{clear}@name = nil\nend\n"), go],
  "write_or_nil" => [desk.("clear", "#{clear}@name = [\"a\"].find { |one| one == \"b\" }\n"), go],
  "write_two" => [desk.("clear", "#{clear}(@name, _ = nil, 1)\n"), go],
  "write_and" => [desk.("clear", "#{clear}@name &&= nil\n"), go],
  "write_rescue" => [desk.("clear", "#{clear}(begin; raise \"a\"; rescue => @name; end; @name = [][0])\n"), go],
  "write_for" => [desk.("clear", "#{clear}(for @name in [nil] do end)\n"), go],
  "write_match" => [desk.("clear", "#{clear}(nil => @name)\n".sub("=> @name", "=> one; one.then { |x| @name = x }")), go],
  "write_block_parameter" => [desk.("clear", "#{clear}[nil].each { |one| @name = one }\n"), go],
  "text_eval" => [desk.("clear", "#{clear}instance_eval(\"@name = nil\")\n"), go],
  "text_eval_outside" => [desk.("yield if block_given?"), "d = Desk.new; d.fill; d.after { d.instance_eval(\"@name = nil\") }"],
  "text_eval_beside" => [desk.("DROP.call(self)", "", "DROP = ->(on) { on.instance_eval(\"@name = nil\") }\n"), go],
  "text_eval_class" => [desk.("clear", "  class_eval(\"def clear = @name = nil\")\n"), go],
  "text_eval_binding" => [desk.("clear", "#{clear}binding.eval(\"@name = nil\")\n"), go],
  "text_eval_parts" => [desk.("clear", "#{clear}instance_eval(\"@na\#{:me} = nil\")\n"), go],
  "block_eval" => [desk.("Drop.of(self)", "", "class Drop\n  def self.of(on) = on.instance_eval { @name = nil }\nend\n"), go],
  "block_exec" => [desk.("Drop.of(self)", "", "class Drop\n  def self.of(on) = on.instance_exec(nil) { |one| @name = one }\nend\n"), go],
  "attr_plain" => [desk.("self.name = nil", "  attr_writer :name\n"), go],
  "attr_two_lines" => [desk.("self.name = nil", "  attr_writer :size,\n              :name\n"), go],
  "attr_list" => [desk.("self.name = nil", "  attr_writer(*%i[name])\n"), go],
  "attr_text" => [desk.("self.name = nil", "  attr_writer \"name\"\n"), go],
  "attr_quoted" => [desk.("self.name = nil", "  attr_writer :\"name\"\n"), go],
  "attr_constant" => [desk.("self.name = nil", "  NAMES = [:name].freeze\n  attr_writer(*NAMES)\n"), go],
  "attr_old" => [desk.("self.name = nil", "  attr :name, true\n"), go],
  "attr_sent" => [desk.("self.name = nil", "  send(:attr_writer, :name)\n"), go],
  "attr_each" => [desk.("self.name = nil", "  %i[name].each { |one| attr_writer one }\n"), go],
  "attr_alias" => [desk.("self.name = nil", "  class << self\n    alias made attr_writer\n  end\n  made :name\n"), go],
  "attr_outside" => [desk.("yield if block_given?", "  attr_accessor :size,\n                :name\n"), "d = Desk.new; d.fill; d.after { d.name = nil }"],
  "attr_outside_list" => [desk.("yield if block_given?", "  attr_accessor(*%i[name])\n"), "d = Desk.new; d.fill; d.after { d.name = nil }"],
  "attr_in_a_module" => [desk.("self.name = nil", "  include Named\n", "", "module Named\n  attr_writer :size,\n              :name\nend\n"), go],
  "attr_above" => [desk.("self.name = nil", "", "", "class Above\n  attr_writer :size,\n              :name\nend\n"), go],
  "set_sent_in_parts" => [desk.("clear", "#{clear}send(\"instance_variable_\#{:set}\", :@name, nil)\n"), go],
  "set_by_name_list" => [desk.("clear", "#{clear}public_send(%w[instance variable set].join(\"_\"), :@name, nil)\n"), go],
  "library_set" => [desk.("clear", "#{clear}initialize_dup(Desk.new)\n"), go],
  "library_above" => ["require \"delegate\"\nclass Desk < SimpleDelegator\n  def fill = @delegate_sd_obj = \"a\"\n  def after\n    return \"b\" unless @delegate_sd_obj\n\n    __setobj__(nil)\n    @delegate_sd_obj\n  end\nend\n", "d = Desk.new(1); d.fill; d.after"],
  "library_scanner" => ["require \"set\"\nclass Desk < Thread::Queue\n  def fill = @name = \"a\"\n  def after\n    return \"b\" unless @name\n\n    marshal\n    @name\n  end\n  def marshal = clear\nend\n", go],
  "self_changed" => [desk.("Low.go(self)", "", "class Low\n  def self.go(on) = on.singleton_class.class_eval { define_method(:fill) { @name = [][0] } }\nend\n"), "d = Desk.new; d.fill; d.after; d.fill; d.after"],
  "another_self" => ["class Desk\n  def fill = @name = \"a\"\n  def after(other)\n    return \"b\" unless @name\n\n    other.instance_eval { @name }\n  end\nend\n", "d = Desk.new; d.fill; d.after(Desk.new)"],
  "another_self_block" => ["class Desk\n  def fill = @name = \"a\"\n  def after\n    return \"b\" unless @name\n\n    Drop.of { @name }\n  end\nend\nclass Drop\n  def self.of(&) = new.instance_exec(&)\nend\n", go],
  "retried" => ["class Desk\n  def fill = @name = \"a\"\n  def after\n    begin\n      return \"b\" if @name\n      raise \"c\"\n    rescue\n      @name\n    end\n  end\nend\n", "Desk.new.after"],
  "yields_first" => ["class Desk\n  def fill = @name = \"a\"\n  def after\n    yield if block_given?\n    @name\n  end\nend\n", "Desk.new.after"],
  "or_test" => ["class Desk\n  def fill = @name = \"a\"\n  def after(now = nil)\n    return \"b\" unless @name || now.nil?\n\n    yield if block_given?\n    @name\n  end\nend\n", "Desk.new.after"],
  "maybe_filled" => ["class Desk\n  def fill = @name = \"a\"\n  def after(now = false)\n    fill if now\n    yield if block_given?\n    @name\n  end\nend\n", "Desk.new.after"],
  "maybe_filled_block" => ["class Desk\n  def fill = @name = \"a\"\n  def after\n    [].each { fill }\n    puts\n    @name\n  end\nend\n", "Desk.new.after"],
  "raise_before" => ["class Desk\n  def fill = @name = (raise \"a\"; \"a\")\n  def after\n    begin\n      fill\n    rescue\n      yield if block_given?\n    end\n    @name\n  end\nend\n", "Desk.new.after"],
  "class_itself" => ["class Desk\n  class << self\n    def fill = @name = \"a\"\n    def after\n      return \"b\" unless @name\n\n      Low.go\n      @name\n    end\n  end\nend\nclass Low < Desk\n  def self.go = Desk.instance_eval(\"@name = nil\")\nend\n", "Desk.fill; Desk.after", "Desk.after"]
}.freeze
only = ENV["ONLY"].to_s.split(",")
CASES = FORMS.select { |name, _| only.empty? || only.include?(name) }.map { |name, (source, value, target)| [name, source, value, target || "Desk#after"] }.freeze
