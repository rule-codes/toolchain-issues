public import A
public protocol Root: SendableMetatype {}
public protocol Mid: Root {}
public protocol Top: Mid {}
extension H: Top {}
