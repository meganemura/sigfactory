# frozen_string_literal: true

# Run with bundle exec ruby verification/leaks/run.rb --advice.
# Exercise the printed replacement, including the positive case. A guard
# that raises for every input can look successful on bad values alone.
module Advice
  def self.check(label, source, signature, witness, subject, line)
    example = Examples::Example.new(label, source, signature, line, witness)
    exercise(example) do |rows|
      rows.select { _1["subject"] == subject && _1["line"] == line }.map { _1.fetch("what") }
    end
  end

  def self.repair(name, mod, site, explicit)
    label = [name, site, explicit].join("/")
    type = explicit ? "::#{name}" : name
    signature = "class #{name}\nend\nclass Desk\n  def take: (#{type} item) -> untyped\nend\n"
    guard = "#{name} === item"
    code = <<~CODE
      require "json"
      class #{name}; end
      class Desk
        def take(item)
          raise TypeError unless #{guard}
          item
        end
      end
    CODE
    files = { "lib/desk.rb" => code }
    setup = ""
    case site
    when :body then code << "class Desk; include #{mod}; end\n"
    when :send then code << "Desk.send(:include, #{mod})\n"
    when :test
      files["test/setup.rb"] = "[Desk].each { |klass| klass.include(#{mod}) }\n"
      setup = "load 'test/setup.rb'; "
    end
    setup += "desk = Desk.new; good = ::#{name}.new; bad = #{mod}::#{name}.allocate; "
    before = setup + "desk.take(bad).equal?(bad) && (begin; desk.take(good); false; rescue TypeError; true; end)"
    rows = check(label, files, signature, before, "item of Desk#take", 4)
    replacements = rows.flat_map { _1.scan(/Use `([^`]+)`/).flatten }
    # Never run arbitrary output from a diagnostic.
    raise "#{label}: #{rows.inspect}" unless replacements == ["::#{guard}"]

    files["lib/desk.rb"] = code.sub(guard, replacements.first)
    after = setup + "desk.take(good).equal?(good) && (begin; desk.take(bad); false; rescue TypeError; true; end)"
    left = check("#{label}/repaired", files, signature, after, "item of Desk#take", 4)
    raise "#{label}: #{left.inspect}" unless left.empty?
  end

  def self.nested(top, guard)
    label = "nested/#{top}/#{guard}"
    prefix = top ? "class Card\nend\n" : ""
    signature = prefix + "module Box\n  class Card\n  end\n  class Desk\n    def take: (Card item) -> untyped\n  end\nend\n"
    source = prefix + <<~CODE
      module Box
        class Card; end
        class Desk
          def take(item)
            raise TypeError unless #{guard} === item
            item
          end
        end
      end
    CODE
    run = "desk = Box::Desk.new; good = Box::Card.new; "
    run += if guard == "Card"
             "desk.take(good).equal?(good) && (begin; desk.take(7); false; rescue TypeError; true; end)"
           elsif top
             "desk.take(::Card.new).class == ::Card && (begin; desk.take(good); false; rescue TypeError; true; end)"
           else
             "begin; desk.take(good); false; rescue NameError; true; end"
           end
    rows = check(label, source, signature, run, "item of Box::Desk#take", prefix.lines.size + 5)
    raise "#{label}: #{rows.inspect}" if rows.empty? || rows.any? { _1.include?("Use `::Card ===") }
    return unless guard == "Card"

    replacements = rows.flat_map { _1.scan(/Use `([^`]+)`/).flatten }
    raise "#{label}: #{rows.inspect}" unless replacements == ["::Box::Card === item"]

    repaired = source.sub("Card === item", replacements.first)
    wrong = top ? "::Card.new" : "7"
    witness = run.sub("desk.take(7)", "desk.take(#{wrong})")
    left = check("#{label}/repaired", repaired, signature, witness, "item of Box::Desk#take", prefix.lines.size + 5)
    raise "#{label}: #{left.inspect}" unless left.empty?
  end

  def self.run
    repairs = [%w[Parser JSON], %w[Status Process]].product(%i[body send test], [true, false])
    repairs.each { |(name, mod), site, explicit| repair(name, mod, site, explicit) }
    controls = [true, false].product(%w[Card ::Card])
    controls.each { |top, guard| nested(top, guard) }
    puts "#{repairs.size} top-level repairs, 2 nested repairs, #{controls.size} namespace controls, 0 mismatches"
  end
end
