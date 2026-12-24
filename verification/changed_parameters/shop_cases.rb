# frozen_string_literal: true

# A list that a method puts into the parameters of a request, or gives to a call on them, and
# that is changed through them. In the form of bin/probe, all in one booted shop, a class each;
# PART (0 to 2) lays a third of them, AT the ones of these numbers, and SET=1 takes a Set, which the parameters keep as it is, where they
# copy an Array and a Hash. `bag` is an ActionController::Parameters.
# name => the body between the list and `list.last`
FORMS = {
  "right, the bag stands beside the list" => "bag[:word] = \"b\"\n    bag.each_pair { |key, _| key.to_s }",
  "right, a bag of the list's last" => "kept = bag.permit(:word)\n    kept[:word] = list.to_a.last",
  "put in, then pushed" => "bag[:list] = list\n    bag[:list] << 1",
  "put in, pushed in a block over the pairs" => "bag[:list] = list\n    bag.each_pair { |_, held| held << 1 }",
  "put in, pushed in a block over the values" => "bag[:list] = list\n    bag.each_value { |held| held << 1 }",
  "put in, pushed by a local of the bag" => "bag[:list] = list\n    held = bag[:list]\n    held << 1",
  "what fetch gives back" => "bag.fetch(:list, list) << 1",
  "what fetch gives back, by a local" => "held = bag.fetch(:list, list)\n    held << 1",
  "what the block of fetch gives" => "bag.fetch(:list) { list } << 1",
  "what the block of fetch gives, by a local" => "held = bag.fetch(:list) { list }\n    held << 1",
  "what the block of delete gives" => "bag.delete(:list) { list } << 1",
  "what the block of delete gives, by a local" => "held = bag.delete(:list) { list }\n    held << 1",
  "an or write into the bag" => "(bag[:list] ||= list) << 1",
  "an or write into the bag, pushed later" => "bag[:list] ||= list\n    bag[:list] << 1",
  "a multiple write into the bag" => "bag[:list], _ = list, 1\n    bag[:list] << 1",
  "merged in" => "all = bag.merge(list: list)\n    all[:list] << 1",
  "merged in place" => "bag.merge!(list: list)\n    bag[:list] << 1",
  "a default" => "all = bag.with_defaults(list: list)\n    all[:list] << 1",
  "a new bag of the list" => "all = ActionController::Parameters.new(list: list)\n    all[:list] << 1",
  "a new bag of a hash of the list" => "from = { list: list }\n    all = ActionController::Parameters.new(from)\n    all[:list] << 1",
  "put in within a list" => "bag[:lists] = [list]\n    bag[:lists].first << 1",
  "put in within a hash" => "bag[:lists] = { inner: list }\n    bag[:lists][:inner] << 1",
  "put in by a send" => "bag.public_send(:[]=, :list, list)\n    bag[:list] << 1",
  "right, a method of the class puts another list in" => "store(bag)\n    bag[:list] << 1",
  "the unsafe hash" => "bag[:list] = list\n    bag.to_unsafe_h[:list] << 1",
  "a copy of the bag" => "bag[:list] = list\n    all = bag.dup\n    all[:list] << 1",
  "a permitted part" => "bag[:list] = list\n    all = bag.permit(list: [])\n    all[:list] << 1",
  "transformed values" => "all = bag.merge(word: \"b\").transform_values { |_| list }\n    all[:word] << 1",
  "each gives the bag back, the list in its block" => "bag[:word] = \"b\"\n    bag.each_pair { |key, _| bag[key] = list }\n    bag[:word] << 1",
  "tap hands the bag on" => "bag.tap { |same| same[:list] = list }\n    bag[:list] << 1",
  "then gives the list" => "bag.then { |_| list } << 1",
  "then gives the list, by a local" => "held = bag.then { |_| list }\n    held << 1",
  "a condition with the bag" => "held = bag.key?(:list) ? bag : list\n    held << 1 if held.is_a?(Enumerable)",
  "an or with the bag's value" => "held = bag[:list] || list\n    held << 1",
  "presence of the bag, or the list" => "held = bag.permit(:word).to_h.presence || list\n    held << 1",
  "values_at of a bag with the list" => "bag[:list] = list\n    bag.values_at(:list).first << 1",
  "dig into a bag with the list" => "bag[:list] = list\n    bag.dig(:list) << 1",
  "slice of a bag with the list" => "bag[:list] = list\n    all = bag.slice(:list)\n    all[:list] << 1",
  "a method that takes the bag pushes" => "bag[:list] = list\n    press(bag)",
  "the bag in a variable of the object" => "@bag = bag\n    @bag[:list] = list\n    @bag[:list] << 1",
  "an instance variable of the list, put in" => "@held = list\n    bag[:list] = @held\n    bag[:list] << 1",
  "a bag made by a method of the class" => "all = made(list)\n    all[:list] << 1",
  "a part taken out of the bag" => "bag[:list] = list\n    all = bag.extract!(:list)\n    all[:list] << 1",
  "a hash of all of it" => "bag[:list] = list\n    bag.permit!.to_h[:list] << 1"
}.freeze
KEPT = FORMS.each_with_index.select { |_, at| ENV["AT"] ? ENV["AT"].split(",").include?(at.to_s) : ENV["PART"].nil? || at < 2 || at % 3 == ENV["PART"].to_i }.map { |pair, at| [pair, at] }.freeze
TEXTS = KEPT.to_h do |(_, body), at|
  ["app/models/bag#{at}.rb", <<~RUBY]
    class Bag#{at}
      def read
        list = #{ENV["SET"] ? "Set[\"a\"]" : "[\"a\"]"}
        bag = ActionController::Parameters.new
        #{body}
        list.#{ENV["SET"] ? "to_a.last" : "last"}
      end

      def store(into) = into[:list] = ["c"]

      def press(from) = from[:list] << 1

      def made(list) = ActionController::Parameters.new(list: list)
    end
  RUBY
end.freeze
SHOP = { "config" => "\nSigfactory.infer_types = true\n", "write" => TEXTS }.freeze
CASES = KEPT.map { |(name, _), at| [name, nil, name.start_with?("right") ? "\"a\"" : "1", "Bag#{at}#read"] }.freeze
