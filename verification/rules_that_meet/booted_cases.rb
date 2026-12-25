# frozen_string_literal: true

# The forms of plain_cases.rb in a booted Shop, where the rules that ask who can call a method have their answer. Each
# form has classes of its own name. PART picks the forms: a letter with a number (`B1`), or a range of one letter
# (`B1-B10`). Ruby's value comes from the plain text, run in a process of its own.
load(File.expand_path("plain_cases.rb", __dir__))
plain = CASES
Object.send(:remove_const, :CASES)
from, to = ENV.fetch("PART", "B1-B10").split("-")
letter = from[/[A-Z]+/]
numbers = Range.new(*[from, to || from].map { _1[/\d+/].to_i })
picked = plain.select { |name, *| name[/\A[A-Z]+/] == letter && numbers.cover?(name[/\d+/].to_i) }
ruby = lambda do |source, ask|
  IO.pipe do |read, write|
    pid = fork do
      $stderr.reopen(File::NULL) unless ENV["LOUD"]
      eval(source, TOPLEVEL_BINDING) # rubocop:disable Security/Eval
      write.write(eval(ask, TOPLEVEL_BINDING).inspect) # rubocop:disable Security/Eval
      write.close
      exit!(0)
    end
    write.close
    text = read.read
    Process.wait(pid)
    text.empty? ? nil : text
  end
end
rows = picked.filter_map do |name, source, ask, target|
  value = ruby.(source, ask) or next warn("#{name}: raises")
  id = name[/\A\w+/].downcase
  # A rule that holds a name holds it in every form, so each form has names of its own.
  named = ->(text) { text.gsub(/\b(keep_one|held|got|kept)\b/) { "#{$1}_#{id}" }.gsub(/(?<![\w.])(?:Q|Low|Base|Src|Odd|Go|Quiet|Top|LIMIT|KEPT)\b(?!:\s)/) { |one| one.match?(/[a-z]|\AQ\z/) ? "#{one}#{id}" : "#{one}_#{id.upcase}" } }
  ["app/models/q#{id.downcase}.rb", named.(source), [name, value, value, named.(target)]]
end
SHOP = { "write" => rows.to_h { |path, text, _| [path, text] } }.freeze
CASES = rows.map(&:last).freeze
