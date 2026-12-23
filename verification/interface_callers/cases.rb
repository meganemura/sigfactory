# Ways ordinary code hands a value to a method whose parameter gets an interface from its body.
# Name => [family, the text of a class with `go`]. `go` runs in a booted copy of the shop.
CASES = {
  "ControlRight" => [:control, <<~R],
    def self.show(order) = order.total
    def self.go = show(Order.first!)
  R
  "ControlWrong" => [:mistake, <<~R],
    def self.show(order) = order.total
    def self.go = show(Order.first!.status)
  R
  "ConcernSelf" => [:static, <<~R],
    module Exported
      def export = Index.add(self)
    end
    class Item
      include Exported
      def title = "a"
    end
    class Index
      def self.add(record) = "\#{record.title}"
    end
    def self.go = Item.new.export
  R
  "BaseSelf" => [:static, <<~R],
    class Shape
      def describe = Ruler.measure(self)
    end
    class Circle < Shape
      def area = 3
    end
    class Ruler
      def self.measure(shape) = "\#{shape.area}"
    end
    def self.go = Circle.new.describe
  R
  "SubclassOfType" => [:static, <<~R],
    class Card
      def self.pick = Gift.new
      def self.all = [new, Gift.new]
    end
    class Gift < Card
      def ribbon = "red"
    end
    def self.wrap(card) = "\#{card.ribbon}"
    def pick(kind) = kind == :gift ? Gift.new : Card.new
    def self.go
      card = new.pick(:gift)
      wrap(card) if card.is_a?(Gift)
      cards = [Card.new, Gift.new]
      wrap(cards.last || Gift.new)
    end
  R
  "StiRow" => [:static, <<~R],
    def self.shown(coupon) = "\#{coupon.present_for}"
    def self.go
      gift = GiftCoupon.create!(code: "G", percent: 5)
      shown(Coupon.find(gift.id))
    end
  R
  "ExtendedObject" => [:static, <<~R],
    module Priced
      def price = "3 EUR"
    end
    def self.shown(order) = "\#{order.price}"
    def self.go
      order = Order.first!
      order.extend(Priced)
      shown(order)
    end
  R
  "RespondToGuard" => [:guard, <<~R],
    class Sheet
      def rows = [1]
    end
    class Note
      def text = "a"
    end
    def self.lines(item) = item.rows.size
    def self.item(kind) = kind == 1 ? Sheet.new : Note.new
    def self.go
      item = item(1)
      lines(item) if item.respond_to?(:rows)
    end
  R
  "IsaGuard" => [:control, <<~R],
    class Sheet
      def rows = [1]
    end
    class Note
      def text = "a"
    end
    def self.lines(item) = item.rows.size
    def self.item(kind) = kind == 1 ? Sheet.new : Note.new
    def self.go
      item = item(1)
      lines(item) if item.is_a?(Sheet)
    end
  R
  "KindGuard" => [:guard, <<~R],
    class Sheet
      def kind = :sheet
      def rows = [1]
    end
    class Note
      def kind = :note
    end
    def self.lines(item) = item.rows.size
    def self.item(kind) = kind == 1 ? Sheet.new : Note.new
    def self.go
      item = item(1)
      lines(item) if item.kind == :sheet
    end
  R
  "OpenStructValue" => [:missing, <<~R],
    require "ostruct"
    def self.shown(order) = "\#{order.total}"
    def self.go = shown(OpenStruct.new(total: 3))
  R
  "MethodMissing" => [:missing, <<~R],
    class Settings
      def initialize = @held = { total: 1 }
      def method_missing(name, *) = @held.fetch(name) { super }
      def respond_to_missing?(name, all = false) = @held.key?(name) || super
    end
    def self.shown(order) = "\#{order.total}"
    def self.go = shown(Settings.new)
  R
  "Presenter" => [:missing, <<~R],
    require "delegate"
    class Shown < SimpleDelegator
      def label = "x"
    end
    def self.shown(order) = "\#{order.total}"
    def self.go = shown(Shown.new(Order.first!))
  R
  "StructValue" => [:control, <<~R],
    Row = Struct.new(:total)
    Line = Data.define(:total)
    def self.shown(order) = "\#{order.total}"
    def self.go = [shown(Row.new(1)), shown(Line.new(total: 1))]
  R
  "SingletonDef" => [:static, <<~R],
    def self.shown(order) = "\#{order.total}"
    def self.go
      fake = Object.new
      def fake.total = 3
      shown(fake)
    end
  R
  "RefinedMethod" => [:static, <<~R],
    module Shouts
      refine(String) { def shout = upcase }
    end
    using Shouts
    def self.loud(text) = "\#{text.shout}"
    def self.go = loud("a")
  R
  "NilColumn" => [:nil, <<~R],
    def self.long(text) = text.size
    def self.go
      order = Order.first!
      order.update!(note: "a")
      long(order.note)
    end
  R
  "NilGuarded" => [:nil, <<~R],
    def self.shown(coupon) = "\#{coupon.percent}"
    def self.go
      order = Order.first!
      shown(order.coupon) if order.coupon
    end
  R
  "NilGuardedBySafeCall" => [:nil, <<~R],
    def self.shown(coupon) = "\#{coupon.percent}"
    def self.go
      order = Order.first!
      shown(order.coupon) if order.coupon&.percent
    end
  R
  "NilGuardedByPresent" => [:nil, <<~R],
    def self.long(text) = text.size
    def self.go
      order = Order.first!
      long(order.note) if order.note.present?
    end
  R
  "NilGuardedByReader" => [:nil, <<~R],
    class Slip
      attr_reader :order
      def initialize(order) = @order = order
      def coupon? = order.coupon.present?
      def text = coupon? ? Case.shown(order.coupon) : "none"
    end
    Case = self
    def self.shown(coupon) = "\#{coupon.percent}"
    def self.go = Slip.new(Order.first!).text
  R
  "NilEnv" => [:nil, <<~R],
    def self.long(text) = text.size
    def self.go = long(ENV["PATH"])
  R
  "NilMatch" => [:nil, <<~R],
    def self.long(text) = text.size
    def self.go = long("a1"[/\\d/])
  R
  "NilAnswers" => [:control, <<~R],
    def self.number(text) = text.to_i + 1
    def self.go = number(Order.first!.note)
  R
  "WrittenInBranch" => [:sure, <<~R],
    def self.shown(order, latest)
      order = Order.first! if latest
      "\#{order.total}"
    end
    def self.go = shown(nil, true)
  R
  "WrittenInBlock" => [:sure, <<~R],
    def self.shown(order)
      Order.limit(1).each { |found| order = found }
      "\#{order.total}"
    end
    def self.go = shown(nil)
  R
  "DefinedTest" => [:sure, <<~R],
    def self.shown(item) = defined?(item.title) ? "\#{item.title}" : "none"
    def self.go = shown(3)
  R
  "LeavesBefore" => [:sure, <<~R],
    class Refused < StandardError; end
    def self.allow!(allowed) = allowed || raise(Refused)
    def self.shown(order, allowed)
      allow!(allowed)
      "\#{order.total}"
    end
    def self.go
      shown(nil, false)
    rescue Refused
      "refused"
    end
  R
  "ThrowsBefore" => [:sure, <<~R],
    def self.stop(done) = done ? throw(:done, 1) : nil
    def self.shown(order, done)
      stop(done)
      "\#{order.total}"
    end
    def self.go = catch(:done) { shown(nil, true) }
  R
  "BareSuper" => [:body, <<~R],
    class Sheet
      def show(item) = "\#{item.total}"
    end
    class Long < Sheet
      def show(item)
        "\#{item.status}"
        super
      end
    end
    def self.go = Long.new.show(Order.first!)
  R
  "DefaultPassesOn" => [:body, <<~R],
    def self.label(order) = "\#{order.status}"
    def self.line(order, text = label(order)) = "\#{order.total} \#{text}"
    def self.go = line(Order.first!)
  R
  "Override" => [:family, <<~R],
    class Export
      def self.for(kind) = kind == :sheet ? SheetExport.new : new
      def run(source) = "\#{source.total}"
    end
    class SheetExport < Export
      def run(source) = "\#{source.rows}"
    end
    class Sheet
      def rows = [1]
    end
    def self.exports = [Export.new, SheetExport.new]
    def self.go
      exports.last.run(Sheet.new)
      Export.for(:sheet).run(Sheet.new)
    end
  R
  "OverrideOfType" => [:family, <<~R],
    class Export
      def run(source) = "\#{source.total}"
      def all(source) = run(source)
      def sheet = run(Sheet.new)
    end
    class SheetExport < Export
      def run(source) = "\#{source.rows}"
    end
    class Sheet
      def rows = [1]
    end
    def self.go = SheetExport.new.sheet
  R
  "BothSides" => [:family, <<~R],
    class Sheet
      def rows = [1]
    end
    def self.shown(item) = "\#{item.total}"
    def shown(item) = "\#{item.rows}"
    def self.go = [shown(Order.first!), new.shown(Sheet.new)]
  R
  "Prepended" => [:family, <<~R],
    module Rows
      def shown(item) = item.respond_to?(:rows) ? "rows" : super
    end
    class Printer
      prepend Rows
      def shown(item) = "\#{item.total}"
    end
    class Sheet
      def rows = [1]
    end
    def self.go = Printer.new.shown(Sheet.new)
  R
  "AliasedAround" => [:family, <<~R],
    class Printer
      def shown(item) = "\#{item.total}"
      alias_method :plain, :shown
      define_method(:shown) { |item| item.is_a?(String) ? item : plain(item) }
    end
    def self.go = Printer.new.shown("a")
  R
  "OwnEach" => [:shape, <<~R],
    class Basket
      include Enumerable
      def each(&block) = [1, 2].each(&block)
    end
    def self.sizes(list)
      total = 0
      list.each { |one| total += one }
      list.each(&:to_s)
      total
    end
    def self.go = sizes(Basket.new)
  R
  "YieldingEach" => [:shape, <<~R],
    class Basket
      def each
        yield 1
        yield 2
      end
    end
    def self.sizes(list)
      total = 0
      list.each { |one| total += one }
      total
    end
    def self.go = sizes(Basket.new)
  R
  "RecordLiteral" => [:shape, <<~R],
    def self.id_of(row) = "\#{row[:id]}"
    def self.key_of(row) = row.fetch(:id) { 0 }
    def self.go = [id_of({ id: 1, name: "a" }), key_of({ id: 1 }), id_of(id: 1)]
  R
  "TupleLiteral" => [:shape, <<~R],
    def self.first_of(row) = "\#{row.first}"
    def self.names(row) = row.map { |one| one.to_s }
    def self.go = [first_of([1, "a"]), names([1, "a"]), names([Order.first!, nil])]
  R
  "Callable" => [:shape, <<~R],
    def self.run(step) = step.call(1)
    def self.brief(step) = step.(1)
    def self.go = [run(->(one) { one }), run(method(:Integer)), run(:to_s.to_proc), run(proc { 1 }), brief(->(one) { one })]
  R
  "ClassObject" => [:shape, <<~R],
    def self.build(model) = model.new
    def self.table(model) = "\#{model.table_name}"
    def self.first_of(scope) = scope.limit(1).to_a
    def self.go = [build(Order), table(Order), first_of(Order), first_of(Order.all), first_of(Order.first!.line_items)]
  R
  "Operators" => [:shape, <<~R],
    def self.more(number) = number + 1
    def self.less(number) = number - 1
    def self.minus(number) = -number
    def self.add(list) = list << 1
    def self.go = [more(1), more(1.5), less(Time.current), minus(2), add([1]), add(Set.new), more(1.day)]
  R
  "Lists" => [:shape, <<~R],
    def self.names(list) = list.map { |one| one.to_s }
    def self.each_of(list) = list.each_slice(2) { |one| one }
    def self.go = [names(1..2), names(Set[1]), names({ a: 1 }), names([1].each), names([1].lazy), names(Order.all), each_of([1]), each_of({ a: 1 })]
  R
  "Keywords" => [:shape, <<~R],
    class Maker
      def make(name:, size: 1, &block) = "\#{name}\#{size}"
    end
    def self.made(maker) = maker.make(name: "a") { 1 }
    def self.go = made(Maker.new)
  R
  "Writer" => [:shape, <<~R],
    def self.mark(order)
      order.note = "a"
      order[:note] = "b"
      order.total
    end
    def self.go = mark(Order.first!)
  R
  "Extension" => [:control, <<~R],
    def self.tidy(text) = text.squish
    def self.days(number) = number.days
    def self.go = [tidy(" a "), days(2)]
  R
  "ProtectedReader" => [:protected, <<~R],
    class Box
      def initialize(weight) = @weight = weight
      def heavier?(other) = weight > other.weight
      protected
      attr_reader :weight
    end
    def self.go = Box.new(2).heavier?(Box.new(1))
  R
  "ProtectedDef" => [:protected, <<~R],
    class Box
      def initialize(weight) = @weight = weight
      def heavier?(other) = weight > other.weight
      protected def weight = @weight
    end
    def self.go = Box.new(2).heavier?(Box.new(1))
  R
  "Recursion" => [:control, <<~R],
    class Node
      attr_reader :children
      def initialize(children) = @children = children
    end
    def self.count(node) = 1 + node.children.sum { |one| count(one) }
    def self.go = count(Node.new([Node.new([])]))
  R
  "SplatAndForward" => [:body, <<~R],
    def self.label(order) = "\#{order.status}"
    def self.line(order)
      order.total
      [1].each { |one| [order].each { |two| label(two) } }
      binding.local_variable_get(:order).status
    end
    def self.go = line(Order.first!)
  R
  "ControllerSelf" => [:static, <<~R],
    class Screen
      def draw = Frame.around(self)
    end
    class Wide < Screen
      def columns = 2
    end
    class Frame
      def self.around(screen) = "\#{screen.columns}"
    end
    def self.go = Wide.new.draw
  R
  "ClassSelf" => [:static, <<~R],
    class Import
      def self.start = Queue.push_import(self)
    end
    class Users < Import
      def self.source = "users.csv"
    end
    class Queue
      def self.push_import(import) = "\#{import.source}"
    end
    def self.go = Users.start
  R
  "RescuedError" => [:static, <<~R],
    class Failed < StandardError; end
    class Timeout < Failed
      def seconds = 3
    end
    def self.shown(error) = "\#{error.seconds}"
    def self.go
      raise Timeout
    rescue Failed => error
      error.is_a?(Timeout) ? shown(error) : nil
      shown(error)
    end
  R
  "SplitByFlag" => [:guard, <<~R],
    class Sheet
      def rows = [1]
    end
    class Note
      def text = "a"
    end
    def self.lines(item) = item.rows.size
    def self.words(item) = item.text.size
    def self.build(sheet) = sheet ? Sheet.new : Note.new
    def self.go(sheet = true)
      item = build(sheet)
      sheet ? lines(item) : words(item)
    end
  R
  "ReassignedInBlock" => [:lie, <<~R],
    class Sheet
      def rows = [1]
    end
    def self.lines(item) = item.rows.size
    def self.go
      item = 0
      [1].each { item = Sheet.new }
      lines(item)
    end
  R
  "ReassignedInBlockDirect" => [:direct, <<~R],
    class Sheet
      def rows = [1]
    end
    def self.go
      item = 0
      [1].each { item = Sheet.new }
      item.rows.size
    end
  R
  "NextValue" => [:lie, <<~R],
    class Sheet
      def rows = [1]
    end
    def self.lines(item) = item.rows.size
    def self.go
      items = [1].map do |one|
        next Sheet.new if one == 1
        0
      end
      lines(items.fetch(0))
    end
  R
  "OverloadChoice" => [:lie, <<~R],
    def self.names(list) = list.map { |one| one.to_s }
    def self.part(given) = names([1, 2, 3][given])
    def self.go = part(0..1)
  R
  "SelectAlias" => [:static, <<~R],
    def self.shown(row) = "\#{row.doubled}"
    def self.go = shown(Order.select("orders.*, 2 AS doubled").first!)
  R
  "SelectAliasDirect" => [:direct, <<~R],
    def self.go = Order.select("orders.*, 2 AS doubled").first!.doubled
  R
  "MethodObject" => [:shape, <<~R],
    def self.shown(order) = "\#{order.total}"
    def self.go = Order.all.to_a.map(&method(:shown))
  R
  "LibraryMail" => [:library, <<~R],
    def self.shown(mail) = "\#{mail.subject}"
    def self.go = shown(Mail.new(subject: "a"))
  R
  "LibraryRequest" => [:library, <<~R],
    def self.shown(request) = "\#{request.path}"
    def self.go = [shown(ActionDispatch::Request.new("PATH_INFO" => "/a")), shown(Rack::Request.new("PATH_INFO" => "/a"))]
  R
  "LibraryErrors" => [:library, <<~R],
    def self.shown(errors) = errors.full_messages
    def self.go = [shown(Order.new.errors), shown(Order.first!.errors)]
  R
  "LibraryDocument" => [:library, <<~R],
    def self.shown(node) = node.at_css("p").to_s
    def self.go = shown(Nokogiri::HTML("<p>a</p>"))
  R
  "LibraryUri" => [:library, <<~R],
    def self.shown(uri) = "\#{uri.host}"
    def self.lines(file) = file.read
    def self.go = [shown(URI("http://a.example/")), shown(URI.parse("http://a.example/")), lines(StringIO.new("a")), lines(Rails.root.join("Gemfile"))]
  R
  "LibraryOptions" => [:library, <<~R],
    def self.shown(options) = "\#{options.retries}"
    def self.go
      options = ActiveSupport::OrderedOptions.new
      options.retries = 3
      shown(options)
    end
  R
  "LibraryInquirer" => [:library, <<~R],
    def self.live?(environment) = environment.test?
    def self.go = [live?(Rails.env), live?("test".inquiry)]
  R
  "LibraryDuration" => [:library, <<~R],
    def self.later(length) = length.from_now
    def self.shown(length) = length.in_minutes
    def self.go = [later(2.days), shown(2.hours)]
  R
  "Association" => [:library, <<~R],
    def self.newest(orders) = orders.newest_first
    def self.paid(orders) = orders.paid_total
    def self.go = [newest(Order.placed), paid(Coupon.first!.orders)]
  R
  "DelegateMissing" => [:missing, <<~R],
    def self.shown(item) = "\#{item.summary}"
    def self.go = shown(LineItem.new(order: Order.first!))
  R
  "StoreAccessor" => [:library, <<~R],
    def self.shown(customer) = "\#{customer.theme}"
    def self.go = shown(Customer.first!)
  R
  "MadeAtRunTime" => [:static, <<~R],
    class Sheet
      %w[rows columns].each { |name| define_method(name) { [name] } }
      def self.field(name) = define_method(name) { name }
      field :title
    end
    def self.lines(item) = item.rows.size
    def self.named(item) = "\#{item.title}"
    def self.go = [lines(Sheet.new), named(Sheet.new)]
  R
  "HashWithSingleton" => [:static, <<~R],
    def self.shown(row) = "\#{row.total}"
    def self.go
      row = { total: 3 }
      row.define_singleton_method(:total) { self[:total] }
      shown(row)
    end
  R
  "ModuleValue" => [:shape, <<~R],
    module Csv
      def self.export(rows) = rows.size
    end
    module Pdf
      module_function
      def export(rows) = rows.size
    end
    def self.run(format) = format.export([1])
    def self.go = [run(Csv), run(Pdf), run({ csv: Csv, pdf: Pdf }.fetch(:csv))]
  R
  "GuardMethod" => [:guard, <<~R],
    class Item
      def sheet? = false
    end
    class Sheet < Item
      def sheet? = true
      def rows = [1]
    end
    class Folder
      def items = [Sheet.new, Item.new]
      def first_item = items.first || Item.new
    end
    def self.lines(item) = item.rows.size
    def self.go
      item = Folder.new.first_item
      lines(item) if item.sheet?
      Folder.new.items.select(&:sheet?).map { |one| lines(one) }
    end
  R
  "RaisesForOthers" => [:sure, <<~R],
    class Parser
      def self.check!(size) = size.zero? ? raise(ArgumentError, "empty") : nil
      def self.parse(text, size)
        check!(size)
        text.strip
      end
    end
    def self.go
      Parser.parse(0, 0)
    rescue ArgumentError
      "empty"
    end
  R
  "ReturnsByLoop" => [:sure, <<~R],
    def self.shown(order, list)
      list.each { |one| return one if one }
      "\#{order.total}"
    end
    def self.go = shown(nil, [1])
  R
  "SeenOnSelf" => [:after, <<~R],
    class Report
      def initialize = @total = nil
      def fill = @total = "3"
      def shown = @total ? line : "none"
      def line = @total.size
    end
    def self.print_line(report) = "\#{report.line}"
    def self.go
      report = Report.new
      report.fill
      report.shown
      print_line(Report.new)
    end
  R
  "SeenOnSelfNoCaller" => [:after, <<~R],
    class Report
      def initialize = @total = nil
      def fill = @total = "3"
      def shown = @total ? line : "none"
      def line = @total.size
    end
    def self.go
      report = Report.new
      report.fill
      report.shown
    end
  R
  "ClearedBetween" => [:after, <<~R],
    def self.clear(order) = order.drop_it
    def self.go
      order = Order.first!
      return unless order.coupon
      clear(order)
      order.coupon.percent
    end
  R
  "ClearedDirect" => [:after, <<~R],
    def self.go
      order = Order.first!
      return unless order.coupon
      other = order
      other.drop_it
      order.coupon.percent
    end
  R
  "PrivateSeen" => [:after, <<~R],
    class Slip
      def shown(text) = "\#{wrap(text)}"
      def go = shown("a")
      private def wrap(text) = text.strip
    end
    def self.call_it(slip) = slip.shown(3)
    def self.go = call_it(Slip.new)
  R
  "OverloadDirect" => [:direct, <<~R],
    def self.part(given) = [1, 2, 3][given].map { |one| one.to_s }
    def self.go = part(0..1)
  R
  "NextDirect" => [:direct, <<~R],
    class Sheet
      def rows = [1]
    end
    def self.go
      items = [1].map do |one|
        next Sheet.new if one == 1
        0
      end
      items.fetch(0).rows.size
    end
  R
  "FlagDirect" => [:direct, <<~R],
    class Sheet
      def rows = [1]
    end
    class Note
      def text = "a"
    end
    def self.build(sheet) = sheet ? Sheet.new : Note.new
    def self.go(sheet = true)
      item = build(sheet)
      sheet ? item.rows.size : item.text.size
    end
  R
  "SelfDirect" => [:direct, <<~R],
    module Exported
      def export = "\#{title}"
      def export_it = "\#{self.title}"
    end
    class Item
      include Exported
      def title = "a"
    end
    def self.go = [Item.new.export, Item.new.export_it]
  R
  "MissingDirect" => [:direct, <<~R],
    class Settings
      def initialize = @held = { total: 1 }
      def method_missing(name, *) = @held.fetch(name) { super }
      def respond_to_missing?(name, all = false) = @held.key?(name) || super
    end
    def self.go = [Settings.new.total, OpenStruct.new(total: 3).total]
  R
  "ExtendDirect" => [:direct, <<~R],
    module Priced
      def price = "3 EUR"
    end
    def self.go
      order = Order.first!
      order.extend(Priced)
      order.price
    end
  R
  "Advice" => [:after, <<~R],
    def self.lines(order) = [order.total, order.status, order.note]
    def self.go = lines(Order.first!)
  R
}

SLIP = <<~R
  class Slip
    def initialize = @amount_held = nil
    def fill_slip = @amount_held = "3"
    def slip_shown = @amount_held ? slip_wide : "none"
    def slip_wide = @amount_held.size
  end
R
CASES.merge!({
  "OutsideCaller" => [:after, SLIP.gsub("slip_", "outer_").gsub("_slip", "_outer").gsub("amount_held", "outer_held") + <<~R],
    def self.print_wide(slip) = "\#{slip.outer_wide}"
    def self.go = print_wide(Slip.new)
  R
  "NoOutsideCaller" => [:after, SLIP + <<~R],
    def self.go = Slip.new.slip_shown
  R
  "ClearedByWriter" => [:after, <<~R],
    def self.clear(order) = order.coupon = nil
    def self.go
      order = Order.first!
      return unless order.coupon
      clear(order)
      order.coupon.percent
    end
  R
  "ClearedByUpdate" => [:after, <<~R],
    def self.clear(order) = order.update!(coupon: nil)
    def self.go
      order = Order.first!
      return unless order.coupon
      clear(order)
      order.coupon.percent
    end
  R
  "TestedThenCleared" => [:after, <<~R],
    def self.clear(order) = order.coupon = nil
    def self.go
      order = Order.first!
      if order.coupon&.percent
        clear(order)
        order.coupon.percent
      end
    end
  R
})

# Mistakes whose finding must stay.
CASES.merge!({
  "MistakeId" => [:mistake, "def self.shown(order) = \"\#{order.line_items.size}\"\ndef self.go = shown(Order.first!.id)\n"],
  "MistakeModel" => [:mistake, "def self.shown(order) = \"\#{order.placed_at}\"\ndef self.go = shown(Customer.first!)\n"],
  "MistakeText" => [:mistake, "def self.shown(order) = \"\#{order.total}\"\ndef self.go = shown(\"3\")\n"],
  "MistakeNil" => [:mistake, "def self.shown(order) = \"\#{order.total}\"\ndef self.go = shown(nil)\n"],
  "MistakeList" => [:mistake, "def self.shown(order) = \"\#{order.total}\"\ndef self.go = shown([Order.first!])\n"],
  "MistakeClass" => [:mistake, "def self.shown(order) = \"\#{order.placed_at}\"\ndef self.go = shown(Order)\n"],
  "MistakeColumn" => [:mistake, "def self.shown(text) = text.squish\ndef self.go = shown(Order.first!.total)\n"],
  "MistakeUnion" => [:mistake, <<~R],
    class Sheet
      def size_of = 1
    end
    class Note
      def text = "a"
    end
    def self.shown(item) = "\#{item.columns_held}"
    def self.item(kind) = kind == 1 ? Sheet.new : Note.new
    def self.go = shown(item(1))
  R
})

# Objects of the app's own classes that answer a name which no signature shows on the class.
CASES.merge!({
  "HeldByOpenStruct" => [:answers, <<~R],
    require "ostruct"
    class Row < OpenStruct; end
    def self.shown(row) = "\#{row.total}"
    def self.go = shown(Row.new(total: 3))
  R
  "HeldByOptions" => [:answers, <<~R],
    class Opts < ActiveSupport::OrderedOptions; end
    def self.shown(row) = "\#{row.total}"
    def self.go = shown(Opts.new.tap { _1.total = 3 })
  R
  "HeldByOwnMissing" => [:answers, <<~R],
    class Row
      attr_reader :order
      delegate_missing_to :order
      def initialize(order) = @order = order
    end
    def self.shown(row) = "\#{row.total}"
    def self.go = shown(Row.new(Order.first!))
  R
  "HeldByModelMissing" => [:answers, <<~R],
    class Person < ApplicationRecord
      self.table_name = "customers"
      has_one :latest, foreign_key: :customer_id, class_name: "Order"
      delegate_missing_to :latest
    end
    def self.shown(row) = "\#{row.total}"
    def self.go = shown(Person.find_by!(name: "a"))
  R
  "HeldByFaultMissing" => [:answers, <<~R],
    class Fault < StandardError
      def method_missing(name, *) = name == :order_total ? 3 : super
      def respond_to_missing?(name, all = false) = name == :order_total || super
    end
    def self.shown(fault) = "\#{fault.message} \#{fault.order_total}"
    def self.go = shown(Fault.new("a"))
  R
  "MadeFromText" => [:answers, <<~R],
    class Row
      %w[total size].each { class_eval "def \#{_1} = 3" }
    end
    def self.shown(row) = "\#{row.total}"
    def self.go = shown(Row.new)
  R
  "MadeOnSingleton" => [:answers, <<~R],
    class Row; end
    def self.shown(row) = "\#{row.planned}"
    def self.go
      row = Row.new
      row.singleton_class.attr_accessor(:planned)
      row.planned = 3
      shown(row)
    end
  R
  "ReaderInSingletonBody" => [:answers, <<~R],
    class Row; end
    def self.shown(row) = "\#{row.planned_a}"
    def self.go
      row = Row.new
      class << row
        attr_accessor :planned_a
      end
      row.planned_a = 3
      shown(row)
    end
  R
  "ReaderOfModule" => [:answers, <<~R],
    class Row; end
    module Planned
      attr_accessor :planned_b
    end
    def self.shown(row) = "\#{row.planned_b}"
    def self.go
      row = Row.new.extend(Planned)
      row.planned_b = 3
      shown(row)
    end
    def self.kept
      row = Row.new
      row.extend(Planned)
      shown(row)
    end
  R
  "ReaderOfModuleKept" => [:answers, <<~R],
    class Row; end
    module Planned
      attr_accessor :planned_c
    end
    def self.shown(row) = "\#{row.planned_c}"
    def self.go
      row = Row.new
      row.extend(Planned)
      shown(row)
    end
  R
  "DefOfModuleNew" => [:answers, <<~R],
    class Row; end
    PLANNED = Module.new { def planned_d = 3 }
    def self.shown(row) = "\#{row.planned_d}"
    def self.go
      row = Row.new
      row.extend(PLANNED)
      shown(row)
    end
  R
  "ExtendedByLibrary" => [:answers, <<~R],
    class Row
      def each = yield(1)
    end
    def self.shown(rows) = rows.each_slice(2).to_a
    def self.go
      rows = Row.new
      rows.extend(Enumerable)
      shown(rows)
    end
  R
  "SingleForwarded" => [:answers, <<~R],
    require "forwardable"
    class Row; end
    def self.shown(row) = "\#{row.planned_e}"
    def self.go
      row = Row.new
      row.extend(SingleForwardable)
      row.def_delegator "[1, 2]", :size, :planned_e
      shown(row)
    end
  R
  "TextOnObject" => [:answers, <<~R],
    class Row; end
    def self.shown(row) = "\#{row.planned_f}"
    def self.go
      row = Row.new
      row.instance_eval("def planned_f = 3")
      shown(row)
    end
  R
  "NameInConstant" => [:answers, <<~R],
    class Row; end
    NAMES = %i[planned_g planned_h]
    def self.shown(row) = "\#{row.planned_g}"
    def self.go
      row = Row.new
      NAMES.each { |name| row.define_singleton_method(name) { 3 } }
      shown(row)
    end
  R
  "TwoNames" => [:answers, <<~R],
    require "forwardable"
    class Row
      extend Forwardable
      def_delegator :@list, :size, :sum_of
      def initialize(list) = @list = list
    end
    def self.shown(row) = "\#{row.sum_of} \#{row.planned_i}"
    def self.go
      row = Row.new([1])
      row.define_singleton_method(:planned_i) { 3 }
      shown(row)
    end
  R
  "RaisesOnPurpose" => [:expects, <<~R],
    def self.shown(row) = "\#{row.total}"
    def self.raised
      yield
      nil
    rescue NoMethodError => e
      e.name
    end
    def self.go = (raised { shown(nil) } == :total) || raise
  R
  "CaughtByCaller" => [:expects, <<~R],
    def self.shown(row) = "\#{row.total}"
    def self.tried = shown(nil)
    def self.go
      tried
    rescue NoMethodError
      "none"
    end
  R
  "RetriedWithLog" => [:expects, <<~R],
    def self.shown(row) = "\#{row.total}"
    def self.go
      Rails.error.handle(NoMethodError) { shown(nil) }
    end
  R
  "ReturnInEnsure" => [:expects, <<~R],
    def self.shown(row) = "\#{row.total}"
    def self.go
      shown(nil)
    ensure
      return 1
    end
  R
  "BreakInEnsure" => [:expects, <<~R],
    def self.shown(row) = "\#{row.total}"
    def self.go
      [1].each do
        shown(nil)
      ensure
        break
      end
    end
  R
  "ThreadSwallows" => [:expects, <<~R],
    def self.shown(row) = "\#{row.total}"
    def self.go
      t = Thread.new { shown(nil) }
      t.report_on_exception = false
      t.join rescue nil
    end
  R
  "NeverCalledBlock" => [:expects, <<~R],
    def self.shown(row) = "\#{row.total}"
    def self.held(&block) = block
    def self.go = held { shown(nil) } && 1
  R
  "FetchDefault" => [:expects, <<~R],
    def self.shown(row) = "\#{row.total}"
    def self.go = { a: 1 }.fetch(:a) { shown(nil) }
  R
})

# Calls that reach another method than the one the checker names.
CASES.merge!({
  "OwnNew" => [:reached, <<~R],
    class Label
      def self.new(order) = order ? super : nil
      def initialize(order)
        @text = "\#{order.total}"
      end
    end
    def self.label(order) = Label.new(order)
    def self.go = [label(Order.first!), label(nil)].size
  R
  "SubclassInitialize" => [:reached, <<~R],
    class Label
      def self.build(order) = new(order)
      def initialize(order)
        @text = "\#{order.total}"
      end
    end
    class Blank < Label
      def initialize(*) = nil
    end
    def self.go = [Label.build(Order.first!), Blank.build(nil)].size
  R
  "SubclassInitializeForward" => [:reached, <<~R],
    class Label
      def self.build(order) = new(order)
      def initialize(order)
        @text = "\#{order.total}"
      end
    end
    class Blank < Label
      def initialize(order = nil) = super(order || Order.first!)
    end
    def self.go = [Label.build(Order.first!), Blank.build(nil)].size
  R
  "PrependedInitialize" => [:reached, <<~R],
    module Filled
      def initialize(order) = super(order || Order.first!)
    end
    class Label
      prepend Filled
      def initialize(order)
        @text = "\#{order.total}"
      end
    end
    def self.label(order) = Label.new(order)
    def self.go = label(nil) && 1
  R
  "AliasOfFirst" => [:reached, <<~R],
    class Label
      def text(order) = "\#{order.total}"
      alias_method :plain, :text
      def text(order) = order ? plain(order) : "none"
      def show(order) = text(order)
    end
    def self.go = Label.new.show(nil)
  R
  "ReopenedLater" => [:reached, <<~R],
    class Label
      def text(order) = "\#{order.total}"
      def show(order) = text(order)
    end
    class Label
      def text(order) = order.nil? ? "none" : "a"
    end
    def self.go = Label.new.show(nil)
  R
  "ConditionalDef" => [:reached, <<~R],
    class Label
      if Rails.env.local?
        def text(order) = "none"
      else
        def text(order) = "\#{order.total}"
      end
      def show(order) = text(order)
    end
    def self.go = Label.new.show(nil)
  R
  "SingletonOfOne" => [:reached, <<~R],
    class Label
      def text(order) = "\#{order.total}"
      def show(order) = text(order)
    end
    def self.go
      label = Label.new
      def label.text(_order) = "none"
      label.show(nil)
    end
  R
  "ConcernOverride" => [:reached, <<~R],
    module Quiet
      extend ActiveSupport::Concern
      def text(order) = order ? super : "none"
    end
    class Label
      def text(order) = "\#{order.total}"
      def show(order) = text(order)
    end
    class Small < Label
      include Quiet
    end
    def self.go = [Label.new.show(Order.first!), Small.new.show(nil)].size
  R
  "ValidatedValue" => [:reached, <<~R],
    class Form
      include ActiveModel::Model
      attr_reader :order
      def order=(order)
        @order = order.itself
        @total = order.total
      end
    end
    class Loose < Form
      def order=(order)
        super if order
      end
    end
    def self.go = [Form.new(order: Order.first!), Loose.new(order: nil)].size
  R
  "RescuedInBody" => [:reached, <<~R],
    def self.text(order)
      "\#{order.total}"
    rescue NoMethodError
      "none"
    end
    def self.go = text(nil)
  R
  "RescuedInCallee" => [:reached, <<~R],
    def self.plain(order) = "\#{order.total}"
    def self.text(order)
      plain(order)
    rescue NoMethodError
      "none"
    end
    def self.go = text(nil)
  R
  "RescuedInModifier" => [:reached, <<~R],
    def self.text(order) = (order.total.to_s rescue "none")
    def self.go = text(nil)
  R
  "HandledInBody" => [:reached, <<~R],
    def self.text(order) = Rails.error.handle(fallback: -> { "none" }) { "\#{order.total}" }
    def self.go = text(nil)
  R
  "SuppressedInBody" => [:reached, <<~R],
    def self.text(order)
      suppress(NoMethodError) { return "\#{order.total}" }
      "none"
    end
    def self.go = text(nil)
  R
  "HelperRescuesInBody" => [:reached, <<~R],
    def self.quietly
      yield
    rescue NoMethodError
      "none"
    end
    def self.text(order) = quietly { "\#{order.total}" }
    def self.go = text(nil)
  R
  "AroundRescueFrom" => [:reached, <<~R],
    class Worker
      include ActiveSupport::Rescuable
      rescue_from(NoMethodError) { "none" }
      def run(order)
        text(order)
      rescue => e
        rescue_with_handler(e) || raise
      end
      def text(order) = "\#{order.total}"
    end
    def self.go = Worker.new.run(nil) && 1
  R
})
