- With types from bodies on, a private method's parameters stay untyped where a class makes the method public again (`public :name`, `protected :name`, or a list the text does not give), and where a call of the name with no receiver sits in a block of another class, which `instance_eval` may run on an instance of the first.
  Before, such a call could pass a value the written type did not hold.
