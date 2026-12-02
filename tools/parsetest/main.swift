import Foundation
let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
func show(_ d: Date?) -> String { d.map { f.string(from: $0) } ?? "nil" }
var fails = 0
func check(_ label: String, _ got: String, _ want: String) {
    if got != want { fails += 1; print("FAIL \(label): got \(got) want \(want)") } else { print("ok   \(label): \(got)") }
}
let gs = "\u{1D}"
check("gs1 GS", show(BoxText.parseGS1("]d201034009359100761727033110AB12C\(gs)21XYZ")?.expiry), "2027-03-31")
check("gs1 gtin", BoxText.parseGS1("0103400935910076172703001\(0)ABC")?.gtin ?? "nil", "03400935910076")
check("gs1 dd00", show(BoxText.parseGS1("01034009359100761728020010LOT1")?.expiry), "2028-02-29")
check("gs1 human", show(BoxText.parseGS1("(01)03400935910076(17)290430(10)K1")?.expiry), "2029-04-30")
check("gs1 batch", BoxText.parseGS1("(01)03400935910076(17)290430(10)K1")?.batch ?? "nil", "K1")
check("ean13 only", BoxText.parseGS1("6111234567890") == nil ? "nil" : "parsed", "nil")
check("EXP 03/2027", show(BoxText.expiry(in: ["DOLIPRANE", "LOT A123 EXP 03/2027"])), "2027-03-31")
check("FAB vs EXP", show(BoxText.expiry(in: ["FAB: 01/2025", "EXP: 01/2028"])), "2028-01-31")
check("EXP. next line", show(BoxText.expiry(in: ["EXP.", "11-2027"])), "2027-11-30")
check("PER 12.26", show(BoxText.expiry(in: ["PER 12.26"])), "2026-12-31")
check("untagged latest", show(BoxText.expiry(in: ["05/2025", "05/2028"])), "2028-05-31")
check("dd/mm/yyyy", show(BoxText.expiry(in: ["EXP 15/06/2027"])), "2027-06-15")
check("yyyy-mm", show(BoxText.expiry(in: ["EXP 2027-09"])), "2027-09-30")
check("month name", show(BoxText.expiry(in: ["EXP MARS 2027"])), "2027-03-31")
check("price ignored", show(BoxText.expiry(in: ["PPV 23.50 DH"])), "nil")
check("FAB+PER one line", show(BoxText.expiry(in: ["FAB 01/2025 PER 01/2027"])), "2027-01-31")
check("superieur no kw", show(BoxText.expiry(in: ["superieur 05/2026", "EXP 05/2028"])), "2028-05-31")
let names = BoxText.nameCandidates([("PPV 23.50 DH", 0.05), ("DOLIPRANE 1000 mg", 0.12), ("paracétamol", 0.06), ("EXP 03/2027", 0.04), ("8 comprimés", 0.05)])
check("names", names.joined(separator: "|"), "Doliprane 1000 mg|paracétamol")
print(fails == 0 ? "ALL OK" : "\(fails) FAILED"); exit(fails == 0 ? 0 : 1)
