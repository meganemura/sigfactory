# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../conditions"
require_relative "../diagnosis"
require_relative "../parameters"
require_relative "../picked_values"
require_relative "filled_texts"
require_relative "../filtered_lists"
require_relative "../results"
require_relative "test_nils"
require_relative "tested_slices"
require_relative "../trees"

module Sigfactory
  # The refusals of a nil on a value that the code tested right before:
  #
  #     order.line_items.first.sku if order.line_items.any?
  #     order.placed_at.to_date if order.placed_at?
  #     ENV["PORT"].to_i if ENV["PORT"]
  #
  # and, behind `return if counts.empty?`, `top.first` where the line in
  # between is `top = counts.max_by { |_, count| count }`.
  #
  # What is given as an argument counts too, as `File.basename(ENV["LOG"])` if
  # `ENV["LOG"]`, and so does a slice behind a test of how long the text is
  # (TestedSlices). `edits` gives the places to write those without a nil.
  #
  # The checker follows a test of a local and of a reader that signatures
  # call pure. It takes each other call for a new value, so it says that
  # `first` may be nil in the branch where the association has records.
  #
  # Three tests settle the value. The same call, as written, that gave
  # something: only calls that ask and take nothing away count, so
  # `queue.shift.size if queue.shift` stays. A column's own question, `placed_at?`,
  # which is true for no nil. And a question of how many records a
  # relation holds, for `first`, `last`, and the like on it: a relation holds no
  # nil. A list may, so its type has to say that it does not.
  #
  # A fourth holds for the record that a query hands its block: a test of the
  # key of a `belongs_to`, `vote.comment.body if vote.comment_id`, where the
  # database refuses a key that names no row. The block may do nothing with the
  # record ahead of the read but read its columns and associations, and nothing
  # at all that may take a row away: another record of the query may hold the
  # same key.
  #
  # What runs between the test and the call may change the answer. So the
  # text between may not write what the value is read from, hand it on, or
  # call anything on it that is not a question or a read; where the value is
  # read from self, it may call nothing on self.
  #
  # It is pure: a text, a diagnostic, and the calls the checker found in. It
  # knows Prism and nothing of Steep or files.
  class TestedValues
    MAYBE = /\AType `(?=[^`]*(?:\| nil\b|\(nil \|))\([^`]*\)` does not have method/ #: Regexp

    # The methods of Ruby and Rails that give the same value for the same
    # receiver and arguments, or ask the database again.
    STEADY = %i[
      [] all at chomp compact dig downcase fetch find_by first fragment host hostname index keys last limit match max min not order parent_id password path port presence query
      reverse rindex scheme second sort squish strip third to_a to_date to_i to_s to_sym to_time uniq upcase user userinfo values where
    ].freeze #: Array[Symbol]

    # What gives a record of a relation, and nil only where it has none.
    PICKS = %i[first last take sample].freeze #: Array[Symbol]

    # What gives an element of a list and leaves it one shorter.
    TAKES = %i[pop shift].freeze #: Array[Symbol]

    # What holds something wherever the list or the hash it is called on does.
    AS_MANY = %i[collect each_with_index entries group_by keys map reverse shuffle sort sort_by tally to_a uniq values].freeze #: Array[Symbol]
    AS_MANY_WITH = %i[each_slice zip].freeze #: Array[Symbol]

    # What else a list or a hash is asked, or gone through, and stays as it is.
    ASKS = %i[compact count detect each each_cons each_key each_pair each_value each_with_object filter filter_map find flat_map inject join partition reduce reject select slice sum].freeze #: Array[Symbol]

    # What gives an element of a list or a pair of a hash, and nil only where
    # it is empty. Each may take a block.
    ENDS = %i[max max_by min min_by].freeze #: Array[Symbol]

    # What gives two elements at once, both nil where the list is empty.
    PAIRS = %i[minmax minmax_by].freeze #: Array[Symbol]

    BOTH = ".then { |both| [(both[0]||::Kernel.raise), (both[1]||::Kernel.raise)] }" #: String

    # The classes of what holds its elements itself.
    LISTS = %w[Array Set].freeze #: Array[String]
    RELATION = /\A::(?:[\w:]+::ActiveRecord_(?:Relation|AssociationRelation|Associations_(?:Unsaved)?CollectionProxy)#|ActiveRecord::)/ #: Regexp

    # The questions that say a relation holds a record, and that it holds
    # none.
    SOME = %i[any? exists? many? one? present?].freeze #: Array[Symbol]
    NONE = %i[blank? empty? none?].freeze #: Array[Symbol]
    # What raises on a nil, by the constant, or nil for a call on self.
    RAISES = {
      nil => %i[Float Integer URI], "Date" => %i[parse], "DateTime" => %i[parse], "File" => %i[read], "JSON" => %i[parse], "Time" => %i[parse], "URI" => %i[parse]
    }.freeze #: Hash[String?, Array[Symbol]]
    COUNTS = %i[count length size].freeze #: Array[Symbol]

    # The tests of a value itself that hold for no nil, and that hold for one.
    THERE = %i[present? is_a? kind_of? instance_of?].freeze #: Array[Symbol]
    GONE = %i[blank? nil?].freeze #: Array[Symbol]

    KEYS = %i[key? has_key? include? member?].freeze #: Array[Symbol]
    PLAIN = [Prism::SymbolNode, Prism::StringNode, Prism::IntegerNode, Prism::RegularExpressionNode, Prism::TrueNode, Prism::FalseNode, Prism::NilNode].freeze #: Array[Class]

    # What gives its block each element of a list, ahead of all else.
    EACH = %i[
      all? any? collect count detect each each_with_index each_with_object filter filter_map find flat_map group_by map max_by min_by none? partition reject select sort_by sum to_h uniq
    ].freeze #: Array[Symbol]

    # What makes a new relation, whose records a new query loads, and what
    # loads them anew by itself.
    QUERIES = %i[eager_load includes joins left_joins left_outer_joins limit not offset order preload reorder where].freeze #: Array[Symbol]
    BATCHES = %i[find_each].freeze #: Array[Symbol]

    # What a block may call beside the columns, the associations, and the names
    # above, and change no record: questions of plain values, and what puts one
    # into a text or a page. Each stands for a method of Ruby's or of Rails.
    PLAINLY = %i[
      ! != !~ % & * ** + - / < <= <=> == === =~ > >= | ~ -@ +@ abs acts_like? between? blank? capitalize ceil center class content_tag days empty? end_with? even? floor format freeze frozen? html_escape
      html_safe image_tag include? inspect integer? is_a? key? l label link_to ljust lstrip mail_to match? member? negative? new_record? nil? number_to_currency number_with_delimiter odd? p persisted? pluralize positive?
      presence present? print printf puts raw respond_to? rjust round rstrip safe_join scan simple_format split sprintf start_with? strftime sub gsub swapcase t tag then time_ago_in_words titleize to_f to_fs to_param to_s
      truncate truncate_words zero? Integer Float String Array lambda proc sprintf size length count
    ].freeze #: Array[Symbol]
    # What says a value in words or reads a part of it, whichever class writes it.
    WORDS = %w[[] inspect to_param to_s].freeze #: Array[String]
    SENDS = %i[__send__ public_send send try].freeze #: Array[Symbol]

    # What gives a record other columns than its table's.
    CHOOSES = %i[extending from reselect select unscoped with].freeze #: Array[Symbol]

    LISTED = [PLAINLY, STEADY, PICKS, COUNTS, AS_MANY, AS_MANY_WITH, ASKS, EACH, QUERIES].freeze #: Array[Array[Symbol]]

    # The nodes whose body may run again after its end.
    AGAIN = [Prism::WhileNode, Prism::UntilNode, Prism::ForNode].freeze #: Array[Class]

    # @rbs @calls: Hash[[String, Integer, String], Array[Parameters::Call]]
    # @rbs @column: ^(String) -> bool
    # @rbs @reader: ^(String) -> bool
    # @rbs @defines: ^(String, String?) -> bool
    # @rbs @keyed: Hash[String, String]
    # @rbs @acts: ^(String, String?) -> bool
    # @rbs @gives: Hash[String, String]
    # @rbs @shadowed: ^(String) -> bool
    # @rbs @text: ^(String) -> String?
    # @rbs @trees: Hash[String, Prism::Node]

    # column says whether a method, by the name the checker gives it, reads a
    # column or an association of a model; reader whether one gives the same value until its
    # object changes; and defines whether the app may define a method of a
    # name itself, on a class where that is given. keyed has the reader of the
    # key for each reader of an association that gives a record wherever the key
    # of a record just loaded is there. acts says whether the app wrote a method
    # of a name, on a class where that is given, which may change any record,
    # and gives has the class of the record that a reader of an association gives.
    # @rbs calls: Array[Parameters::Call]
    # @rbs column: ^(String) -> bool
    # @rbs reader: ^(String) -> bool
    # @rbs defines: ^(String, String?) -> bool
    # @rbs keyed: Hash[String, String]
    # @rbs acts: ^(String, String?) -> bool
    # @rbs gives: Hash[String, String]
    # @rbs shadowed: ^(String) -> bool
    # @rbs &text: (String) -> String?
    #: (Array[Parameters::Call], ^(String) -> bool, ^(String) -> bool, ^(String, String?) -> bool, ?keyed: Hash[String, String], ?acts: ^(String, String?) -> bool, ?gives: Hash[String, String], ?shadowed: ^(String) -> bool) { (String) -> String? } -> void
    def initialize(calls, column, reader, defines, keyed: {}, acts: ->(_, _) { true }, gives: {}, shadowed: ->(_) { true }, &text)
      @calls = calls.group_by { [_1.path, _1.line, _1.name] }
      @column = column
      @reader = reader
      @defines = defines
      @keyed = keyed
      @acts = acts
      @gives = gives
      @shadowed = shadowed
      @text = text
      @trees = {}
    end

    # Whether the diagnostic refuses a call for a nil that a test in front of
    # it rules out.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def given?(diagnostic)
      return false unless MAYBE.match?(diagnostic.message)

      program = @trees[diagnostic.path] ||= Trees.parse(@text.call(diagnostic.path) || "").value
      path = path_to(program, diagnostic) or return false
      path = path.drop(path.rindex { _1.is_a?(Prism::DefNode) } || 0)
      call = path.last
      value = call.receiver if call.is_a?(Prism::CallNode)
      path = written(path, value) or return false if value.is_a?(Prism::LocalVariableReadNode)
      value = path.last if value.is_a?(Prism::LocalVariableReadNode)
      return false unless value.is_a?(Prism::CallNode) && !PAIRS.include?(value.name)

      settled?(path, value, diagnostic.path)
    end

    # The values of a file that a test in front of them settles, each written
    # with its nil ruled out: the slices of a text or a list, and what is
    # given as an argument or taken apart (`word, at = pairs.max`), where no
    # call on the value is refused (`given?`). The two elements of a `minmax`
    # are written each, since the pair itself is never nil.
    # Each place is as FilteredLists gives it.
    # @rbs path: String
    #: (String) -> Array[FilteredLists::place]
    def edits(path)
      found = [] #: Array[FilteredLists::place]
      values(@trees[path] ||= Trees.parse(@text.call(path) || "").value, [], false) do |way|
        value = way.last
        next unless value.is_a?(Prism::CallNode) && settled?(way, value, path)

        found.push(*(PAIRS.include?(value.name) ? [FilteredLists.behind(value.location, BOTH)] : [FilteredLists.front(value.location, "("), FilteredLists.behind(value.location, "||::Kernel.raise)")]))
      end
      found + parted(path)
    end

    private

    # The reads of a part of a text where a test says that a later part is
    # there, as `name` in `name, value = line.split("=", 2)` behind
    # `return unless value`: `split` gives no nil, and no gap.
    # @rbs path: String
    #: (String) -> Array[FilteredLists::place]
    def parted(path)
      program = @trees[path] or return []
      found = [] #: Array[FilteredLists::place]
      scopes = [program] #: Array[Prism::Node]
      each(program) { scopes << _1 if _1.is_a?(Prism::DefNode) }
      scopes.each do |scope|
        parts = {} #: Hash[Symbol, [Prism::MultiWriteNode, Integer]]
        each_here(scope) do |node|
          next unless node.is_a?(Prism::MultiWriteNode) && split?(node.value, path)

          node.lefts.each_with_index { |name, at| parts[name.name] = [node, at] if name.is_a?(Prism::LocalVariableTargetNode) }
        end
        next if parts.size < 2

        writes = Hash.new(0) #: Hash[Symbol, Integer]
        each_here(scope) { |node| parts.each_key { writes[_1] += 1 if FilteredLists.gives?(node, _1) } }
        parts.select! { |name, _| writes[name] == 1 }
        ways(scope, []) { |way| found.push(*there(way.last)) if later?(way, parts) }
      end
      found
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Array[FilteredLists::place]
    def there(node) = node ? [FilteredLists.front(node.location, "("), FilteredLists.behind(node.location, "||::Kernel.raise)")] : []

    # Whether the last node of the way reads a part of a text, and a test that
    # holds there says that a later one of the same text is there.
    # @rbs way: Array[Prism::Node]
    # @rbs parts: Hash[Symbol, [Prism::MultiWriteNode, Integer]]
    #: (Array[Prism::Node], Hash[Symbol, [Prism::MultiWriteNode, Integer]]) -> bool
    def later?(way, parts)
      read = way.last
      write, place = parts[read.name] if read.is_a?(Prism::LocalVariableReadNode)
      return false unless write && place && read && write.location.end_offset <= read.location.start_offset

      Conditions.holding(way).any? do |held|
        test = held.test
        there = held.truth
        if test.is_a?(Prism::CallNode) && test.arguments.nil? && !test.safe_navigation?
          next false unless (held.truth ? THERE : GONE).include?(test.name)

          test = test.receiver
          there = true
        end
        next false unless there && test.is_a?(Prism::LocalVariableReadNode)

        other, later = parts[test.name]
        other.equal?(write) && !later.nil? && later > place && write.location.end_offset <= test.location.start_offset
      end
    end

    # Whether the value is what `String#split` gives.
    # @rbs node: Prism::Node
    # @rbs path: String
    #: (Prism::Node, String) -> bool
    def split?(node, path)
      node.is_a?(Prism::CallNode) && node.name == :split && node.block.nil? && !node.safe_navigation? && reached(node, path).then { |names| names.any? && names.all?("::String#split") } && !@defines.call("split", "String")
    end

    # Each node of a def, or of the file, with none of another def's.
    # @rbs node: Prism::Node
    # @rbs &block: (Prism::Node) -> void
    #: (Prism::Node) { (Prism::Node) -> void } -> void
    def each_here(node, &block)
      node.compact_child_nodes.each do |inner|
        next if inner.is_a?(Prism::DefNode)

        yield inner
        each_here(inner, &block)
      end
    end

    # The same, each with the nodes from the def down to it.
    # @rbs node: Prism::Node
    # @rbs above: Array[Prism::Node]
    # @rbs &block: (Array[Prism::Node]) -> void
    #: (Prism::Node, Array[Prism::Node]) { (Array[Prism::Node]) -> void } -> void
    def ways(node, above, &block)
      way = [*above, node]
      yield way
      node.compact_child_nodes.each { ways(_1, way, &block) unless _1.is_a?(Prism::DefNode) }
    end

    # Each slice, each call that is an argument or is taken apart, and each
    # `minmax`, with the nodes from the def around it down to it.
    # @rbs node: Prism::Node
    # @rbs above: Array[Prism::Node]
    # @rbs handed: bool
    # @rbs &block: (Array[Prism::Node]) -> void
    #: (Prism::Node, Array[Prism::Node], bool) { (Array[Prism::Node]) -> void } -> void
    def values(node, above, handed, &block)
      way = node.is_a?(Prism::DefNode) ? [node] : [*above, node]
      yield way if node.is_a?(Prism::CallNode) && (handed || TestedSlices.slice?(node) || PAIRS.include?(node.name))
      inside = node.is_a?(Prism::ArgumentsNode) || node.is_a?(Prism::MultiWriteNode) || (handed && [Prism::KeywordHashNode, Prism::AssocNode].any? { _1 === node })
      node.compact_child_nodes.each { values(_1, way, inside, &block) }
    end

    # Whether a test that holds where the value is read says that it is there,
    # with nothing between them that changes it.
    # @rbs path: Array[Prism::Node]
    # @rbs value: Prism::CallNode
    # @rbs file: String
    #: (Array[Prism::Node], Prism::CallNode, String) -> bool
    def settled?(path, value, file)
      Conditions.holding(path).any? { |held| !held.outside && settles?(held, value, file) && !between(path, held.test, value).any? { changes?(_1, value, file) } } || found?(path, value, file) || chosen?(path, value, file) || drawn?(path, value, file) || literal?(path, value, file) || keyed?(path, value, file) || handed?(path, value, file)
    end

    # Whether a statement in front of the value handed it to a method that
    # raises on a nil, as `uri = URI.parse(res["location"])` does. A statement
    # around a block that the value is in says nothing, since the block may run later.
    # @rbs path: Array[Prism::Node]
    # @rbs value: Prism::CallNode
    # @rbs file: String
    #: (Array[Prism::Node], Prism::CallNode, String) -> bool
    def handed?(path, value, file)
      here = path.drop(path.rindex { Conditions::BLOCKS.include?(_1.class) } || 0)
      here.each_cons(2).any? do |node, inner|
        next false unless node.is_a?(Prism::StatementsNode)

        node.body.take_while { !_1.equal?(inner) }.any? do |line|
          if line.is_a?(Prism::LocalVariableWriteNode) || line.is_a?(Prism::InstanceVariableWriteNode)
            # `uri = URI(uri.query)` raised for the query of another one.
            next false if changes?(line, value, file)

            line = line.value
          end
          line.is_a?(Prism::CallNode) && raises?(line, value, file) && steady?(value, file) && between(path, line, value).none? { changes?(_1, value, file) }
        end
      end
    end

    # Whether the call raises where the value is nil. The checker names no
    # method for a call whose argument it refused, so a constant that the app
    # has a class of too, as `Labels::URI` in Labels, says nothing.
    # @rbs call: Prism::CallNode
    # @rbs value: Prism::CallNode
    # @rbs file: String
    #: (Prism::CallNode, Prism::CallNode, String) -> bool
    def raises?(call, value, file)
      on = call.receiver
      return false unless on.nil? || on.is_a?(Prism::ConstantReadNode) || (on.is_a?(Prism::ConstantPathNode) && on.parent.nil?)

      given = call.arguments&.arguments || [] #: Array[Prism::Node]
      owner = on && on.name.to_s

      named = owner ? "::#{owner}.#{call.name}" : "::Kernel##{call.name}"
      given.one? && same?(given.first, value) && !!RAISES[owner]&.include?(call.name) && reached(call, file).all?(named) && !@defines.call(call.name.to_s, owner) && !(on.is_a?(Prism::ConstantReadNode) && @shadowed.call(on.name.to_s))
    end

    # Whether the value is an association of the record that a query hands the
    # block around it, behind a test of its key.
    # @rbs path: Array[Prism::Node]
    # @rbs value: Prism::CallNode
    # @rbs file: String
    #: (Array[Prism::Node], Prism::CallNode, String) -> bool
    def keyed?(path, value, file)
      record = value.receiver
      return false unless record.is_a?(Prism::LocalVariableReadNode) && value.arguments.nil? && value.block.nil?

      keys = reached(value, file).map { @keyed[_1] }.uniq
      key = keys.first if keys.one?
      return false unless key

      at = path.rindex { Conditions::BLOCKS.include?(_1.class) } or return false
      call = path[at - 1] if at.positive?
      block = path[at]
      return false unless call.is_a?(Prism::CallNode) && block.is_a?(Prism::BlockNode) && FilledTexts.given?(block, record) && loaded?(call, key[/\A[^#]+/].to_s, file)
      return false unless Conditions.holding(path).any? { !_1.outside && asks?(_1, record, key, file) }

      # `vote.comment.body if vote.comment_id` runs what is behind it first.
      upto = path.drop(at).filter_map { _1.predicate.location.end_offset if _1.is_a?(Prism::IfNode) || _1.is_a?(Prism::UnlessNode) }.push(value.location.start_offset).max
      upto = block.location.end_offset if again?(path.drop(at + 1), block)
      only_read?(block, record.name, upto, file) && keeps_rows?(block, file)
    end

    # Whether the test says that the key of the record is there.
    # @rbs held: Conditions::Held
    # @rbs record: Prism::LocalVariableReadNode
    # @rbs key: String
    # @rbs file: String
    #: (Conditions::Held, Prism::LocalVariableReadNode, String, String) -> bool
    def asks?(held, record, key, file)
      test = held.test
      return false unless test.is_a?(Prism::CallNode) && !test.safe_navigation?
      return held.truth && test.arguments.nil? && reached(test, file).then { |names| names.any? && names.all?(key) } if same?(test.receiver, record)

      read = test.receiver
      read.is_a?(Prism::CallNode) && !read.safe_navigation? && same?(read.receiver, record) && test.arguments.nil? && test.block.nil? &&
        (held.truth ? THERE : GONE).include?(test.name) && !@defines.call(test.name.to_s, nil) && reached(read, file).then { |names| names.any? && names.all?(key) }
    end

    # Whether the call hands its block records that a query loads for it, of
    # the class or of a relation.
    # @rbs call: Prism::CallNode
    # @rbs owner: String
    # @rbs file: String
    #: (Prism::CallNode, String, String) -> bool
    def loaded?(call, owner, file)
      list = call.receiver
      query = BATCHES.include?(call.name) ? call : list
      return false unless query.is_a?(Prism::CallNode) && (query.equal?(call) || (EACH.include?(call.name) && QUERIES.include?(query.name)))

      names = reached(query, file)
      return false unless names.any? && names.all? { RELATION.match?(_1) || _1 == "#{owner}.#{query.name}" }

      [call, query].none? { @defines.call(_1.name.to_s, owner.delete_prefix("::")) } && parts(query).none? { _1.is_a?(Prism::CallNode) && CHOOSES.include?(_1.name) }
    end

    # Whether code of the block may run a second time on one record.
    # @rbs inside: Array[Prism::Node]
    # @rbs block: Prism::Node
    #: (Array[Prism::Node], Prism::Node) -> bool
    def again?(inside, block)
      return true if inside.any? { AGAIN.include?(_1.class) || Conditions::BLOCKS.include?(_1.class) }

      found = false
      each(block) { found = true if _1.is_a?(Prism::RetryNode) || _1.is_a?(Prism::RedoNode) }
      found
    end

    # Whether all that the block does with the local up to the offset is to
    # read a column or an association of it.
    # @rbs block: Prism::Node
    # @rbs name: Symbol
    # @rbs upto: Integer
    # @rbs file: String
    #: (Prism::Node, Symbol, Integer, String) -> bool
    def only_read?(block, name, upto, file)
      reads = [] #: Array[Prism::Node]
      ours = [] #: Array[Prism::Node]
      each(block) do |node|
        next if node.location.start_offset > upto
        return false if FilteredLists.gives?(node, name) && !node.is_a?(Prism::RequiredParameterNode)

        reads << node if node.is_a?(Prism::LocalVariableReadNode) && node.name == name
        next unless node.is_a?(Prism::CallNode) && node.arguments.nil? && node.block.nil?

        of = node.receiver
        next unless of.is_a?(Prism::LocalVariableReadNode) && of.name == name

        names = reached(node, file)
        ours << of if names.any? && names.all? { @column.call(_1) || @reader.call(_1) }
      end
      reads.all? { |read| ours.any? { _1.equal?(read) } }
    end

    # Whether each call of the block is known to take no row away and to write
    # no record. It lists what is harmless: any other call may run a method, a
    # job, or a callable of the app's that does. Behind the nil the checker does
    # not say what a call reaches, so there the app may write no method of the
    # name.
    # @rbs block: Prism::Node
    # @rbs file: String
    #: (Prism::Node, String) -> bool
    def keeps_rows?(block, file)
      each(block) do |node|
        case node
        when Prism::YieldNode, Prism::SuperNode, Prism::ForwardingSuperNode, Prism::CallOperatorWriteNode, Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallTargetNode, Prism::XStringNode then return false
        when Prism::BlockArgumentNode then return false unless node.expression.is_a?(Prism::SymbolNode) && quiet?(node.expression.unescaped, [])
        when Prism::CallNode
          # What a template writes its text to.
          next if node.receiver.is_a?(Prism::InstanceVariableReadNode) && node.receiver.name == :@output_buffer

          names = reached(node, file)
          name = node.name.to_s
          if SENDS.include?(node.name)
            sent = node.arguments&.arguments&.first
            return false unless sent.is_a?(Prism::SymbolNode)

            name = sent.unescaped
            names = [] #: Array[String]
          end
          next if names.empty? && (owner = record_of(node.receiver, file)) && @column.call("::#{owner}##{name}") && !@acts.call(name, owner)
          return false unless quiet?(name, names)
        end
      end
      true
    end

    # The class of the record that a chain of associations gives, nil where the
    # node is none. The nil that the checker sees on the way does not count.
    # @rbs node: Prism::Node?
    # @rbs file: String
    #: (Prism::Node?, String) -> String?
    def record_of(node, file)
      return unless node.is_a?(Prism::CallNode)

      names = reached(node, file).uniq
      owner = record_of(node.receiver, file) if names.empty?
      names = ["::#{owner}##{node.name}"] if owner
      @gives[names.first.to_s] if names.one?
    end

    # @rbs name: String
    # @rbs names: Array[String]
    #: (String, Array[String]) -> bool
    def quiet?(name, names)
      return true if names.any? && names.all? { @column.call(_1) || @reader.call(_1) }

      listed = LISTED.any? { _1.include?(name.to_sym) } && !TAKES.include?(name.to_sym)
      return true if name.end_with?("_path", "_url")
      return false unless listed

      WORDS.include?(name) || (names.empty? ? !@acts.call(name, nil) : names.none? { @acts.call(name, _1[/\A::(.+)[#.]/, 1]) })
    end

    # Whether the value is picked from a list or a hash that is written out
    # with something in it, there or in the one line that gives the local, or
    # in a frozen constant of the file.
    # @rbs path: Array[Prism::Node]
    # @rbs value: Prism::CallNode
    # @rbs file: String
    #: (Array[Prism::Node], Prism::CallNode, String) -> bool
    def literal?(path, value, file)
      list = source(value.receiver, file)
      case list
      when Prism::ArrayNode, Prism::HashNode, Prism::CallNode then filled?(list) && picked?(value, file)
      when Prism::LocalVariableReadNode
        given = written(path, list)&.last
        !given.nil? && filled?(given) && picked?(value, file) && between(path, given, value).none? { changes?(_1, value, file) }
      when Prism::ConstantReadNode
        given = constant(list.name, file)
        given.is_a?(Prism::CallNode) && given.name == :freeze && filled?(given.receiver) && picked?(value, file)
      else false
      end
    end

    # The value of a constant that the file writes once.
    # @rbs name: Symbol
    # @rbs file: String
    #: (Symbol, String) -> Prism::Node?
    def constant(name, file)
      program = @trees[file] or return
      writes = [] #: Array[Prism::ConstantWriteNode]
      each(program) { writes << _1 if _1.is_a?(Prism::ConstantWriteNode) && _1.name == name }
      writes.first&.value if writes.one?
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def filled?(node)
      case node
      when Prism::ArrayNode, Prism::HashNode then node.elements.any? { PickedValues.element?(_1) }
      when Prism::CallNode
        # `Set[1, 2]`
        node.name == :[] && node.receiver&.slice&.delete_prefix("::") == "Set" && !@defines.call("[]", "Set") && (node.arguments&.arguments || []).any? { PickedValues.element?(_1) }
      else false
      end
    end

    # Whether the value is a slice of what a block is given, from a list whose
    # texts are all long enough: `line.split.map { |word| word[0].upcase }`.
    # @rbs path: Array[Prism::Node]
    # @rbs value: Prism::CallNode
    # @rbs file: String
    #: (Array[Prism::Node], Prism::CallNode, String) -> bool
    def drawn?(path, value, file)
      read = value.receiver
      return false unless TestedSlices.slice?(value) && (need = TestedSlices.needs(value))

      at = path.rindex { _1.is_a?(Prism::BlockNode) } or return false
      call = path[at - 1] if at.positive?
      block = path[at]
      return false unless call.is_a?(Prism::CallNode) && block.is_a?(Prism::BlockNode) && FilledTexts.given?(block, read) && (list = call.receiver)

      program = @trees[file] or return false
      least = if EACH.include?(call.name) then FilledTexts.least(list, program)
              elsif FilledTexts::MATCHES.include?(call.name) then FilledTexts.matched(call, program)
              end
      return false if least.nil?

      # The block of `gsub` gets what its own pattern matched.
      chain = EACH.include?(call.name) ? [call, *FilledTexts.chain(list)] : [call]
      ours = chain.all? do |node|
        names = reached(node, file)
        names.any? && names.all? { _1.match?(/\A::(?:Array|Enumerable|String|Kernel)#/) } && %w[Array Enumerable String].none? { @defines.call(node.name.to_s, _1) }
      end
      # The signature of `scan` says that an element may be a list, which one
      # of a pattern with no group is not.
      scans = chain.last&.name == :scan
      least >= need && ours && reached(value, file).all? { _1.start_with?("::String#") || (scans && _1 == "::Array#[]") } && between(path, list, value).none? { changes?(_1, value, file) }
    end

    # Whether the value is a slice in the branch of a `case` that asks for
    # another slice of the same text.
    # @rbs path: Array[Prism::Node]
    # @rbs value: Prism::CallNode
    # @rbs file: String
    #: (Array[Prism::Node], Prism::CallNode, String) -> bool
    def chosen?(path, value, file)
      return false unless TestedSlices.slice?(value)

      # A block runs later, on what the value is by then.
      inside = path.drop((path.rindex { Conditions::BLOCKS.include?(_1.class) } || -1) + 1)
      inside.each_cons(2).any? do |node, branch|
        next false unless node.is_a?(Prism::CaseNode) && branch.is_a?(Prism::WhenNode) && (asked = node.predicate)

        sliced?(value, file) { TestedSlices.chosen?(asked, branch, value, _1) } && between(path, asked, value).none? { changes?(_1, value, file) }
      end
    end

    # @rbs node: Prism::Node
    # @rbs diagnostic: Diagnostic
    #: (Prism::Node, Diagnostic) -> Array[Prism::Node]?
    def path_to(node, diagnostic)
      return unless diagnostic.line.between?(node.location.start_line, node.location.end_line)

      node.compact_child_nodes.each do |child|
        path = path_to(child, diagnostic)
        return [node, *path] if path
      end
      place = TestNils.place(node) if node.is_a?(Prism::CallNode)
      [node] if place && place.start_line == diagnostic.line && place.start_character_column == diagnostic.column
    end

    # The nodes down to the value that a local holds where it is read, nil
    # unless the def writes it once, in a line that runs before the read.
    # What runs in between changes no local that is written once.
    # @rbs path: Array[Prism::Node]
    # @rbs read: Prism::LocalVariableReadNode
    #: (Array[Prism::Node], Prism::LocalVariableReadNode) -> Array[Prism::Node]?
    def written(path, read)
      around = path.first or return
      places = [] #: Array[Prism::Node]
      each(around) { places << _1 if FilteredLists.gives?(_1, read.name) }
      write = places.first
      return unless places.one? && write.is_a?(Prism::LocalVariableWriteNode)

      path.each_cons(2).with_index do |(node, inner), at|
        next unless node.is_a?(Prism::StatementsNode)

        before = node.body.take_while { !_1.equal?(inner) }
        return [*path.take(at + 1), write, write.value] if before.any? { _1.equal?(write) }
      end
      nil
    end

    # Whether the test, as it came out, says that the value is there.
    # @rbs held: Conditions::Held
    # @rbs value: Prism::CallNode
    # @rbs path: String
    #: (Conditions::Held, Prism::CallNode, String) -> bool
    def settles?(held, value, path)
      test = held.test
      return held.truth && steady?(value, path) if same?(test, value)
      return true if sliced?(value, path) { |list| TestedSlices.there?(test, held.truth, value, list) }
      return false unless test.is_a?(Prism::CallNode) && !test.safe_navigation?

      of = test.receiver
      return steady?(value, path) if same?(of, value) && (held.truth ? THERE : GONE).include?(test.name)
      return held.truth && question?(test, value, path) if test.name.to_s == "#{value.name}?"
      return held.truth && key?(test, value, path) if KEYS.include?(test.name)

      list = source(value.receiver, path)
      picked?(value, path) && steady?(list, path) && some?(held, list)
    end

    # Whether the value is one that a relation, a list, or a hash holds, and
    # nil only where there is none.
    # @rbs value: Prism::CallNode
    # @rbs path: String
    #: (Prism::CallNode, String) -> bool
    def picked?(value, path)
      return false unless value.arguments.nil?
      return value.block.nil? && (relation?(value, path) || listed?(value, path)) if PICKS.include?(value.name)
      return value.block.nil? && whole?(value, path, "Array") if TAKES.include?(value.name)
      return !leaves?(value.block) && whole?(value, path, *LISTS) if PAIRS.include?(value.name)
      return false unless ENDS.include?(value.name)

      !leaves?(value.block) && (listed?(value, path) || pair?(value, path))
    end

    # Whether the value is picked from a list, or from the walk of one with
    # the place of each element, as in `words.each_with_index.max`.
    # @rbs value: Prism::CallNode
    # @rbs path: String
    #: (Prism::CallNode, String) -> bool
    def listed?(value, path)
      list = value.receiver
      whole?(value, path, *LISTS) || (list.is_a?(Prism::CallNode) && [AS_MANY, AS_MANY_WITH].any? { _1.include?(list.name) } && whole?(value, path, "Enumerator"))
    end

    # Whether a `break` in the block may give nil on a list that holds
    # something.
    # @rbs block: Prism::Node?
    #: (Prism::Node?) -> bool
    def leaves?(block)
      left = false
      each(block) { left = true if _1.is_a?(Prism::BreakNode) } if block
      left
    end

    # The list or the hash that a chain of calls starts from, each of which
    # gives as many as it is given, or none for none: `words` in
    # `words.map(&:size).sort`.
    # @rbs node: Prism::Node?
    # @rbs path: String
    #: (Prism::Node?, String) -> Prism::Node?
    def source(node, path)
      return node unless node.is_a?(Prism::CallNode) && [AS_MANY, AS_MANY_WITH].any? { _1.include?(node.name) } && node.receiver && (node.arguments.nil? || AS_MANY_WITH.include?(node.name)) && !node.safe_navigation? && !leaves?(node.block)

      names = reached(node, path)
      names.any? && names.all? { _1.match?(/\A::(?:Array|Hash|Set|Enumerable)#/) } && %w[Array Hash Set Enumerable].none? { @defines.call(node.name.to_s, _1) } ? source(node.receiver, path) : node
    end

    # Whether the value is picked from a hash, which gives a pair.
    # @rbs value: Prism::CallNode
    # @rbs path: String
    #: (Prism::CallNode, String) -> bool
    def pair?(value, path)
      rows = calls_of(value, path)
      rows.any? && %w[Hash Enumerable].none? { @defines.call(value.name.to_s, _1) } && rows.all? do |row|
        type = row.receiver_type.to_s
        type.start_with?("::Hash[") && type.end_with?("]") && Results.arms(type).one? && row.reached == ["::Enumerable##{value.name}"]
      end
    end

    # @rbs one: Prism::Node?
    # @rbs other: Prism::Node?
    #: (Prism::Node?, Prism::Node?) -> bool
    def same?(one, other) = !one.nil? && !other.nil? && one.class == other.class && one.slice == other.slice

    # Whether the value is a slice of a text or a list that is long enough by
    # the test, which the block asks. An element of a list may be nil itself.
    # @rbs value: Prism::CallNode
    # @rbs path: String
    # @rbs &there: (bool) -> bool
    #: (Prism::CallNode, String) { (bool) -> bool } -> bool
    def sliced?(value, path, &there)
      return false unless TestedSlices.slice?(value)

      names = reached(value, path).uniq
      list = names.all? { _1.start_with?("::Array#") }
      return false unless names.one? && TestedSlices::OWN.include?(names.first) && there.call(list)
      return false if TestedSlices::ASKED.any? { |name| %w[String Array].any? { @defines.call(name.to_s, _1) } }

      steady?(value.receiver, path) && (!list || !TestedSlices.element?(value) || whole?(value, path, "Array"))
    end

    # Whether the value is a slice from a place that `index` found in the same
    # text, held in a local that a line above wrote or a test writes.
    # @rbs path: Array[Prism::Node]
    # @rbs value: Prism::CallNode
    # @rbs file: String
    #: (Array[Prism::Node], Prism::CallNode, String) -> bool
    def found?(path, value, file)
      return false unless TestedSlices.slice?(value)

      Conditions.holding(path).any? do |held|
        next false if held.outside || !held.truth

        test = held.test
        test = written(path, test)&.at(-2) if test.is_a?(Prism::LocalVariableReadNode)
        next false unless test.is_a?(Prism::LocalVariableWriteNode) && sliced?(value, file) { TestedSlices.from?(value, test, _1) }

        between(path, test, value).none? { changes?(_1, value, file) }
      end
    end

    # `order.placed_at?` for `order.placed_at`, where both are of a column.
    # @rbs test: Prism::CallNode
    # @rbs value: Prism::CallNode
    # @rbs path: String
    #: (Prism::CallNode, Prism::CallNode, String) -> bool
    def question?(test, value, path)
      return false unless test.arguments.nil? && value.arguments.nil? && value.block.nil? && test.receiver&.slice == value.receiver&.slice
      return false if @defines.call(test.name.to_s, nil)

      asked = reached(test, path)
      asked.any? && asked.all? { @column.call(_1.delete_suffix("?")) } && (value.receiver.nil? || steady?(value.receiver, path))
    end

    # `ENV.key?("PORT")` for `ENV["PORT"]`, and `prices.key?(id)` for
    # `prices[id]` of a hash whose type holds no nil.
    # @rbs test: Prism::CallNode
    # @rbs value: Prism::CallNode
    # @rbs path: String
    #: (Prism::CallNode, Prism::CallNode, String) -> bool
    def key?(test, value, path)
      root = test.receiver
      return false unless value.name == :[] && same?(root, value.receiver) && same?(test.arguments, value.arguments)

      root.is_a?(Prism::ConstantReadNode) && root.name == :ENV || (steady?(value, path) && whole?(value, path, "Hash"))
    end

    # Whether the test says that the relation the value is picked from has a
    # record.
    # @rbs held: Conditions::Held
    # @rbs from: Prism::Node?
    #: (Conditions::Held, Prism::Node?) -> bool
    def some?(held, from)
      test = held.test
      return false unless test.is_a?(Prism::CallNode) && test.block.nil?

      list = test.receiver
      if same?(list, from)
        return false unless test.arguments.nil?

        return (held.truth ? SOME : NONE).include?(test.name)
      end
      return false unless list.is_a?(Prism::CallNode) && COUNTS.include?(list.name) && list.arguments.nil? && list.block.nil? && same?(list.receiver, from)

      limit = test.arguments&.arguments&.first
      number = limit.value if limit.is_a?(Prism::IntegerNode)
      case test.name
      when :positive? then held.truth
      when :zero? then !held.truth
      when :> then held.truth && !number.nil? && number >= 0
      when :>= then held.truth && !number.nil? && number >= 1
      when :== then number == 0 ? !held.truth : held.truth && !number.nil? && number.positive?
      else false
      end
    end

    # @rbs value: Prism::CallNode
    # @rbs path: String
    #: (Prism::CallNode, String) -> bool
    def relation?(value, path)
      names = reached(value, path)
      names.any? && names.all? { RELATION.match?(_1) }
    end

    # Whether the value is picked from an array, or a hash, whose type holds
    # no nil among its values.
    # @rbs value: Prism::CallNode
    # @rbs path: String
    # @rbs *holders: String
    #: (Prism::CallNode, String, *String) -> bool
    def whole?(value, path, *holders)
      rows = calls_of(value, path)
      rows.any? && [*holders, "Enumerable"].none? { @defines.call(value.name.to_s, _1) } && rows.all? do |row|
        type = row.receiver_type.to_s
        holder = holders.find { type.start_with?("::#{_1}[") } or next false
        given = Results.arms_of_arguments(type)
        inside = (holder == "Enumerator" ? given.first : given.last) if type.end_with?("]") && Results.arms(type).one?
        [["::#{holder}##{value.name}"], ["::Enumerable##{value.name}"]].include?(row.reached) && !inside.nil? && Results.arms(inside).none? { %w[nil untyped top bool].include?(_1) || _1.end_with?("?") }
      end
    end

    # Whether the node, read again, gives what it gave: a local, a constant,
    # self, or an instance variable, and calls on it that only read.
    # @rbs node: Prism::Node?
    # @rbs path: String
    #: (Prism::Node?, String) -> bool
    def steady?(node, path)
      case node
      when Prism::LocalVariableReadNode, Prism::ItLocalVariableReadNode, Prism::ConstantReadNode, Prism::ConstantPathNode, Prism::InstanceVariableReadNode, Prism::SelfNode then true
      when Prism::CallNode
        given = node.arguments&.arguments || [] #: Array[Prism::Node]
        return false unless node.block.nil? && given.all? { plain?(_1) } && (node.receiver.nil? || steady?(node.receiver, path))

        names = reached(node, path)
        return false if names.empty?
        return true if names.all? { @reader.call(_1) || @column.call(_1) }
        # Ruby sets the cause of an error once, as it is raised, and no writer
        # changes it. A class of the app below may have another `cause`.
        return !@defines.call("cause", nil) if names.all?("::Exception#cause")

        !node.receiver.nil? && STEADY.include?(node.name) && names.none? { @defines.call(node.name.to_s, _1[/\A::(.+)[#.]/, 1]) }
      else false
      end
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def plain?(node)
      case node
      when Prism::LocalVariableReadNode then true
      when Prism::RangeNode, Prism::KeywordHashNode, Prism::AssocNode then node.compact_child_nodes.all? { plain?(_1) }
      else PLAIN.include?(node.class)
      end
    end

    # @rbs node: Prism::CallNode
    # @rbs path: String
    #: (Prism::CallNode, String) -> Array[String]
    def reached(node, path)
      rows = calls_of(node, path)
      rows.any? { _1.reached.empty? } ? [] : rows.flat_map(&:reached)
    end

    # What the checker found of the calls of the name where the node stands.
    # A call has no column, so all of a line's have to agree.
    # @rbs node: Prism::CallNode
    # @rbs path: String
    #: (Prism::CallNode, String) -> Array[Parameters::Call]
    def calls_of(node, path)
      line = node.message_loc&.start_line || node.location.start_line
      @calls.fetch([path, line, node.name.to_s], []) + (line == node.location.start_line ? [] : @calls.fetch([path, node.location.start_line, node.name.to_s], []))
    end

    # The code that may run after the test and before the value is read: what
    # stands between them, but for the branch of an `if` whose `else` holds the
    # value, and all of a loop that holds the value and not the test.
    # @rbs path: Array[Prism::Node]
    # @rbs test: Prism::Node
    # @rbs value: Prism::Node
    #: (Array[Prism::Node], Prism::Node, Prism::Node) -> Array[Prism::Node]
    def between(path, test, value)
      from = test.location.end_offset
      upto = value.location.start_offset
      found = [] #: Array[Prism::Node]
      if from > upto
        # `value if test && more` runs what is behind the test, and then goes
        # on from its own start.
        path.each do |node|
          case node
          when Prism::IfNode, Prism::UnlessNode, Prism::WhileNode, Prism::UntilNode
            each(node.predicate) { found << _1 if _1.location.start_offset >= from }
          end
        end
        from = path.grep(Prism::StatementsNode).last&.location&.start_offset || upto
      end
      inside = path.select { AGAIN.include?(_1.class) && !(_1.location.start_offset..._1.location.end_offset).cover?(test.location.start_offset) }
      others = path.each_cons(2).filter_map { |node, inner| node.statements if (node.is_a?(Prism::IfNode) && inner.equal?(node.subsequent)) || (node.is_a?(Prism::UnlessNode) && inner.equal?(node.else_clause)) } #: Array[Prism::Node]
      path.first&.then do |around|
        each(around) do |node|
          place = node.location
          found << node if place.start_offset >= from && place.end_offset <= upto && others.none? { (_1.location.start_offset..._1.location.end_offset).cover?(place.start_offset) }
        end
      end
      inside.first&.then { |again| each(again) { found << _1 } }
      found
    end

    # Whether the node may change what the value is read from.
    # @rbs node: Prism::Node
    # @rbs value: Prism::CallNode
    # @rbs file: String
    #: (Prism::Node, Prism::CallNode, String) -> bool
    def changes?(node, value, file)
      root = root_of(value)
      return true if TestedSlices.part?(value, node)

      case node
      when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableTargetNode
        asked(value).match?(/(?<!\w)#{Regexp.escape(node.name.to_s)}(?!\w)/)
      when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode, Prism::InstanceVariableTargetNode
        !root.is_a?(Prism::LocalVariableReadNode)
      when Prism::IndexOperatorWriteNode, Prism::IndexOrWriteNode, Prism::IndexAndWriteNode, Prism::CallOperatorWriteNode, Prism::CallOrWriteNode, Prism::CallAndWriteNode then true
      when Prism::CallNode then call_changes?(node, value, root, file)
      when Prism::YieldNode, Prism::SuperNode, Prism::ForwardingSuperNode then !root.is_a?(Prism::LocalVariableReadNode)
      else false
      end
    end

    # @rbs node: Prism::CallNode
    # @rbs value: Prism::CallNode
    # @rbs root: Prism::Node?
    # @rbs file: String
    #: (Prism::CallNode, Prism::CallNode, Prism::Node?, String) -> bool
    def call_changes?(node, value, root, file)
      handed = node.arguments
      return true if handed && !root.is_a?(Prism::ConstantReadNode) && hands?(handed, value)

      receiver = node.receiver
      return root.nil? || root.is_a?(Prism::SelfNode) || root.is_a?(Prism::InstanceVariableReadNode) if receiver.nil? || receiver.is_a?(Prism::SelfNode)
      return false unless parts(value).any? { same?(_1, receiver) }
      return true if TAKES.include?(node.name)
      return node.name.end_with?("!", "=") || %i[delete destroy].include?(node.name) if same?(receiver, value)

      # A block that goes through a relation may delete each record of it.
      return false if [ENDS, PAIRS, AS_MANY, AS_MANY_WITH, ASKS].any? { _1.include?(node.name) } && !relation?(value, file)

      !(node.name.end_with?("?") || STEADY.include?(node.name) || PICKS.include?(node.name) || COUNTS.include?(node.name) || parts(value).any? { _1.is_a?(Prism::CallNode) && _1.name == node.name })
    end

    # The value as written, without its blocks, which say nothing of whether
    # it is there.
    # @rbs value: Prism::CallNode
    #: (Prism::CallNode) -> String
    def asked(value) = parts(value).reduce(value.slice) { |text, part| part.is_a?(Prism::CallNode) && (block = part.block) ? text.sub(block.slice) { "" } : text }

    # The value and each value on the way to it.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Array[Prism::Node]
    def parts(node)
      return [] if node.nil?

      node.is_a?(Prism::CallNode) ? [node, *parts(node.receiver)] : [node]
    end

    # What the chain of calls starts at, nil for self.
    # @rbs value: Prism::CallNode
    #: (Prism::CallNode) -> Prism::Node?
    def root_of(value)
      last = parts(value).last
      last unless last.is_a?(Prism::CallNode)
    end

    # Whether the arguments hand on the value or one on the way to it. What a
    # call on one of them gave is another value.
    # @rbs node: Prism::Node
    # @rbs value: Prism::CallNode
    #: (Prism::Node, Prism::CallNode) -> bool
    def hands?(node, value)
      handed = parts(value)
      # A slice is a new text or list each time, and whoever gets it leaves the
      # one it was cut from as it is.
      handed = handed.drop(1) if TestedSlices.slice?(value)
      return true if handed.any? { same?(_1, node) }

      inner = node.compact_child_nodes
      inner = inner.reject { _1.equal?(node.receiver) } if node.is_a?(Prism::CallNode)
      inner.any? { hands?(_1, value) }
    end

    # @rbs node: Prism::Node
    # @rbs &block: (Prism::Node) -> void
    #: (Prism::Node) { (Prism::Node) -> void } -> void
    def each(node, &block)
      yield node
      node.compact_child_nodes.each { each(_1, &block) }
    end
  end
end
