# frozen_string_literal: true

# A parameter that a method keeps in an instance variable, and whether one
# call with nil raises for it. The rule on paper says that a run of the
# method asks the value for `m` where a sure `@x.m` follows a sure `@x = x`.
# Each case is a small class that seems to meet it. "quiet" is a call that
# works, where a finding at the caller would be false.
#
#   ruby verification/stored_callers/cases.rb [NAMES]

CASES = {} # rubocop:disable Style/MutableConstant
def text(name, source) = CASES[name] = source

text "control: through a method on self", <<~RUBY
  class Report
    def run(page)
      @page = page
      headers
    end
    def headers = @page.title
  end
  Report.new.run(nil)
RUBY

# 1. Another write of the variable, which no name between the two shows.
text "write: yield self, and the block writes", <<~RUBY
  class Report
    attr_writer :page
    def run(page)
      @page = page
      yield self if block_given?
      @page.title
    end
  end
  Report.new.run(nil) { |report| report.page = Page.new }
RUBY
text "write: a stored block", <<~RUBY
  class Report
    attr_writer :page
    def initialize(&setup) = @setup = setup
    def run(page)
      @page = page
      @setup.call(self)
      @page.title
    end
  end
  Report.new { |report| report.page = Page.new }.run(nil)
RUBY
text "write: another object, two calls away", <<~RUBY
  class Shelf
    def fill(report) = pick(report)
    def pick(report) = report.page = Page.new
  end
  class Report
    attr_writer :page
    def run(page)
      @page = page
      Shelf.new.fill(self)
      @page.title
    end
  end
  Report.new.run(nil)
RUBY
text "write: a hook that a library's save runs", <<~RUBY
  class Library
    def self.hooks = @hooks ||= []
    def self.before_save(name) = hooks << name
    def save = self.class.hooks.each { send(_1) }
  end
  class Report < Library
    before_save :choose_page
    def run(page)
      @page = page
      save
      @page.title
    end
    def choose_page = @page ||= Page.new
  end
  Report.new.run(nil)
RUBY
text "write: super in a library's class that uses the name", <<~RUBY
  require "set"
  class Tags < Set
    def initialize(hash)
      @hash = hash
      super()
      @hash.size
    end
  end
  Tags.new(nil)
RUBY
text "write: the same store, by a second run of the method", <<~RUBY
  class Report
    def run(page)
      @page = page
      choose unless page
      @page.title
    end
    def choose = run(Page.new)
  end
  Report.new.run(nil)
RUBY

# 2. The run ends before the call, or keeps the exception.
text "end: a break in the block that the method on self runs", <<~RUBY
  class Report
    def run(page)
      @page = page
      each_line { break }
    end
    def each_line
      yield
      @page.title
    end
  end
  Report.new.run(nil)
RUBY
text "end: a throw in a method on self", <<~RUBY
  class Report
    def run(page)
      @page = page
      check
      @page.title
    end
    def check = throw(:skip)
  end
  catch(:skip) { Report.new.run(nil) }
RUBY
text "end: a raise in a method on self, which the caller expects", <<~RUBY
  class Report
    def run(page)
      @page = page
      check
      @page.title
    end
    def check = raise(ArgumentError)
  end
  begin
    Report.new.run(nil)
  rescue ArgumentError
    :refused
  end
RUBY
text "end: the method on self rescues", <<~RUBY
  class Report
    def run(page)
      @page = page
      headers
    end
    def headers
      @page.title
    rescue StandardError
      "none"
    end
  end
  Report.new.run(nil)
RUBY
text "end: an ensure that returns", <<~RUBY
  class Report
    def run(page)
      @page = page
      headers
    end
    def headers
      @page.title
    ensure
      return "none"
    end
  end
  Report.new.run(nil)
RUBY

# 3. Another body answers for the method on self.
text "body: a stub of the method on self", <<~RUBY
  class Report
    def run(page)
      @page = page
      headers
    end
    def headers = @page.title
  end
  report = Report.new
  report.define_singleton_method(:headers) { "none" }
  report.run(nil)
RUBY
text "body: a class made while the app runs", <<~RUBY
  class Report
    def run(page)
      @page = page
      headers
    end
    def headers = @page.title
  end
  Class.new(Report) { def headers = "none" }.new.run(nil)
RUBY

# 4. The object's own need, which no call of new shows (part 2).
text "object: new asks for nothing", <<~RUBY
  class People
    def initialize(import) = @import = import
    def finish = @import.title
  end
  People.new(nil)
RUBY
text "object: a method that rescues", <<~RUBY
  class People
    def initialize(import) = @import = import
    def name = (@import.title rescue "none")
  end
  People.new(nil).name
RUBY
text "object: a subclass hands nil up and answers for itself", <<~RUBY
  class People
    def initialize(import) = @import = import
    def finish = @import.title
  end
  class NoPeople < People
    def initialize = super(nil)
    def finish = "none"
  end
  NoPeople.new.finish
RUBY
text "object: each method needs another value", <<~RUBY
  class Export
    def initialize(page) = @page = page
    def text = @page.title
    def archive = @page.entry
  end
  Export.new(Page.new).text
RUBY

if $PROGRAM_NAME == __FILE__
  pattern = Regexp.new(ARGV.fetch(0, ""))
  CASES.each do |name, source|
    next unless name.match?(pattern)

    space = Module.new
    space.module_eval("class Page\n  def title = \"a\"\nend")
    space.module_eval(source, "case.rb")
    puts "quiet   #{name}"
  rescue NoMethodError => e
    puts "raises  #{name} (#{e.message.lines.first.strip})"
  end
end
