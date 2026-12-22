# Writes every case of cases.rb and app_cases.rb into a Rails app that has
# Grape, one API a file, and says what the built rule gives each.
#
#   ruby app.rb write APP [global]    # app/api, sig/cases, the seeds
#   bin/rails runner app.rb run OUT   # in the app: the real requests
#   ruby app.rb report OUT CHECK...   # beside the output of sigfactory check
#
# `global` takes the cases that change how the whole API answers.
require "fileutils"
require_relative "cases"
require_relative "app_cases"
require_relative "more_cases"
require_relative "form_cases"

GLOBAL = CASES.select { _1[4] }.freeze
# A private name of one class takes the name out of every entity (E6), so
# those cases have a name of their own.
ALL = ((CASES - GLOBAL) + APP_CASES).map { |c| c[0].match?(/\Aa (private|protected) method\z/) ? c.map { |t| t.gsub(/\bid\b/, c[0][/private|protected/]) } : c }.freeze
def cases = ENV["FORMS"] == "1" ? FORM_CASES : ENV["MORE"] == "1" ? MORE_CASES : ENV["GLOBAL"] == "1" ? GLOBAL : ALL

case ARGV[0]
when "write"
  app = ARGV.fetch(1)
  FileUtils.rm_rf(["#{app}/app/api", "#{app}/sig/cases"])
  FileUtils.mkdir_p(["#{app}/app/api", "#{app}/sig/cases"])
  cases.each_with_index do |(_, ruby, sig, call, other), index|
    mod = "C#{index}"
    body = [ruby, "class Api < Grape::API", "  format :json", "  #{other&.fetch(:head)}", "  get('/x') do", call, "  end", "end"].join("\n").gsub("MOD", mod)
    body = body.sub(/^class Api < Grape::API; (class E.*?; end); end\n/, "").sub("class Api < Grape::API\n  format", "class Api < Grape::API\n  #{Regexp.last_match(1)}\n  format") if ruby.include?("class Api <")
    File.write("#{app}/app/api/c#{index}.rb", "module #{mod}\n#{body}\nend\n")
    File.write("#{app}/sig/cases/c#{index}.rbs", "module #{mod}\n#{sig.gsub("MOD", mod)}\nend\n") unless sig.empty?
  end
when "run"
  require "rack/mock"
  if Order.none?
    order = Order.create!(customer: Customer.create!(name: "a"), status: "paid", total: 1, placed_at: Time.now)
    order.line_items.create!(sku: "s", quantity: 1, unit_price: 2)
  end
  rows = cases.each_with_index.map do |(name, *), index|
    api = Object.const_get("C#{index}")::Api
    answer = begin
      response = Rack::MockRequest.new(api).get("/x")
      response.status < 300 ? "works   #{response.body[0, 70]}" : "fails   #{response.status} #{response.body[0, 70]}"
    rescue Exception => e # rubocop:disable Lint/RescueException
      "fails   #{e.class}: #{e.message.lines.first.to_s.strip[0, 70]}"
    end
    "C#{index}\t#{name}\t#{answer}"
  end
  File.write(ARGV.fetch(1), rows.join("\n") + "\n")
when "report"
  said = ARGV.drop(2).map { |file| File.read(file).scan(%r{app/api/c(\d+)\.rb:\d+(?::\d+)?:? *(.*)}).group_by { "C#{_1[0]}" } }
  tally = Hash.new(0)
  File.readlines(ARGV.fetch(1), chomp: true).each do |line|
    mod, name, answer = line.split("\t")
    lines = said.map { |s| (s[mod] || []).map { _1[1] }.uniq }
    refused = lines.any?(&:any?)
    verdict = answer.start_with?("works") ? (refused ? "FALSE" : "ok") : (refused ? "found" : "unseen")
    tally[verdict] += 1
    puts format("%-7s %-4s %-50s %-62s %s", verdict, mod, name[0, 50], answer[0, 62], lines.map { |l| l.join(" ; ")[0, 170] }.uniq.join(" || "))
  end
  puts tally.sort.map { |k, v| "#{k} #{v}" }.join(", ")
end
