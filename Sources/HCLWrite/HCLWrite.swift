/// Makes HCL native syntax source, and makes changes to existing source.
///
/// It works at a lower level than the parser in `HCL`. It keeps details
/// such as the place of comments and newlines when they do not change.
///
/// The API is similar to the XML and HTML DOM. A caller can read nodes out
/// of the tree, and make and insert nodes. The nodes are syntax constructs,
/// not semantic concepts.
///
/// The tree is made of classes. A change
/// to a node through one reference shows through every other reference.
/// The types are not safe to use from more than one task at a time.
public enum HCLWrite {}
