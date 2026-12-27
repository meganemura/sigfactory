- A generated attribute writer takes the type of the variable that it writes, where that has one, so no call can store what the reader's type leaves out.
  Where a class inherits the writer, or includes its module, the variable has no type unless the writer's own class writes it too.
