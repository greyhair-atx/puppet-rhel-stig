type Stigs::UnitState = Variant[
  Struct[{
    Optional['ensure'] => Enum['running', 'stopped'],
    Optional['enable'] => Boolean,
    Optional['masked'] => Boolean[false],
  }],
  Struct[{
    Optional['ensure'] => Enum['stopped'],
    Optional['enable'] => Boolean[false],
    'masked'           => Boolean[true],
  }],
]
