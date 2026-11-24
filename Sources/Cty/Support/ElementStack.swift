/// The elements of the containers that a decoder has open, with those of the
/// innermost container last.
///
/// A decoder keeps its open containers on a stack. If each container there
/// held its own elements, each new element could copy the elements before
/// it. With one array for all of them, a container only remembers where its
/// elements start.
package struct ElementStack<Element> {
  private var elements: [Element] = []

  package init() {}

  /// The position where the elements of a new container start.
  package var end: Int { elements.count }

  package mutating func append(_ element: Element) {
    elements.append(element)
  }

  /// Removes the elements of the innermost container, which start at the
  /// position, and returns them.
  package mutating func removeElements(from start: Int) -> [Element] {
    let result = Array(elements[start...])
    elements.removeSubrange(start...)
    return result
  }
}
