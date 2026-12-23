# frozen_string_literal: true

# Random FactoryBot definitions: what the reading of the booted app says of a
# call that names traits, against what the call gives in a fresh process.
# Usage, in an app with a Customer model:
#   CHECKOUT=<checkout> SEED=1 N=150 bin/rails runner random_definitions.rb
# WRONG is a record that is not saved where the reading says it is.

require "factory_bot"
load "#{ENV.fetch("CHECKOUT")}/lib/sigfactory/reflect.rb" unless defined?(Sigfactory::Reflect)
N = (ENV["N"] || 200).to_i; SEED = (ENV["SEED"] || 1).to_i; R = Random.new(SEED)
FS = Sigfactory::Reflect::FactoryStrategies
def pick(a) = a[R.rand(a.size)]
NAMES = %w[aa bb cc dd ee]
def body(depth = 0)
  Array.new(1 + R.rand(2)) do
    case R.rand(14)
    when 0 then "skip_create"
    when 1 then "to_create { |x| x.save(validate: false) }"
    when 2 then "to_create(&:save!)"
    when 3 then "after(:create) { |x| x.destroy }"
    when 4 then "after(:build) { |x| x.name = \"built\" }"
    when 5 then "after(:build, :create) { |x| x.destroy if x.persisted? }"
    when 6 then "before(:create) { |x| x.name = \"before\" }"
    when 7, 8 then pick(NAMES)
    when 9 then "callback(:after_all) { |x| x.destroy }"
    when 10 then depth.zero? ? "trait(:#{pick(NAMES)}) { #{body(1)} }" : "name { \"n\" }"
    when 11 then "transient { odd { 1 } }"
    else "name { \"n#{R.rand(9)}\" }"
    end
  end.join("; ")
end
def traits(n) = NAMES.sample(n, random: R).map { |t| "trait(:#{t}) { #{body} }" }.join("\n")
def program
  g = R.rand(4).zero? ? "" : NAMES.sample(1 + R.rand(3), random: R).map { |t| "trait(:#{t}) { #{R.rand(2).zero? ? pick(NAMES) : body} }" }.join("\n")
  base = -> { R.rand(3).zero? ? ", traits: [:#{pick(NAMES)}]" : "" }
  one = "factory :one, class: \"Customer\"#{base.()} do\nname { \"Aki\" }\nemail { \"a#{'#{SecureRandom.hex(4)}'}@example.com\" }\n#{R.rand(4).zero? ? body : ""}\n#{traits(R.rand(5))}\n"
  two = "factory :two#{base.()} do\n#{R.rand(3).zero? ? body : ""}\n#{traits(R.rand(4))}\nend\n"
  three = "factory :three, parent: :two do\n#{traits(R.rand(3))}\nend\n"
  "FactoryBot.define do\n#{g}\n#{one}#{two}end\n#{three}end\n"
end
def inside
  r, w = IO.pipe; r.binmode; w.binmode
  pid = fork { r.close; $stderr.reopen("/dev/null"); ActiveRecord::Base.connection_handler.clear_all_connections!(:all) rescue nil
    out = begin; yield; rescue Exception => e; "#{e.class}#{e.message[0, 150] if ENV["MSG"]}"; end; w.write(Marshal.dump(out)); w.close; exit!(0) }
  w.close; d = r.read; Process.wait(pid); Marshal.load(d)
end
stats = Hash.new(0)
N.times do |i|
  text = program
  first = pick([[], %w[one], %w[two], %w[three]])
  told = inside { eval(text, TOPLEVEL_BINDING.dup, __FILE__, __LINE__); FS.values.slice("factory_saved_traited", "factory_called_back_traited", "factory_saved") }
  (stats["reflect #{told}"] += 1; next) unless told.is_a?(Hash)
  said = told.flat_map { |k, vs| vs.select { _1["strategy"] == "create" }.map { |v| [k, v["names"][/\w+/], v["traits"].to_s.scan(/:(\w+)/).flatten, v["traits"]] } }
  said.each do |kind, factory, listed, raw|
    next if kind == "factory_saved"
    stats["#{kind} #{raw == "untyped" ? "any" : "listed"}"] += 1
    4.times do
      call = raw == "untyped" ? NAMES.sample(R.rand(3), random: R) : listed.sample(R.rand(4), random: R)
      call += [call.first] if call.any? && R.rand(5).zero?
      got = inside do
        eval(text, TOPLEVEL_BINDING.dup, __FILE__, __LINE__)
        ActiveRecord::Base.transaction do
          first.each { |f| [[], *NAMES.shuffle(random: R).first(3).map { [_1.to_sym] }].each { |t| FactoryBot.create(f.to_sym, *t) rescue nil } }
          x = FactoryBot.create(factory.to_sym, *call.map(&:to_sym))
          x.persisted? ? "saved" : x.destroyed? ? "destroyed" : "new"
        end
      end
      stats["  gave #{got}"] += 1
      bad = kind == "factory_saved_traited" ? %w[destroyed new].include?(got) : got == "new"
      if bad
        stats["WRONG"] += 1
        puts "WRONG #{i} #{kind} #{raw} create(:#{factory}, #{call}) = #{got}, first #{first}\n#{text}" if stats["WRONG"] < 4
      end
    end
  end
end
p stats
