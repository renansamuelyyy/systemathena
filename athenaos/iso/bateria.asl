// SOMENTE TESTE: uma bateria e um carregador de mentira na máquina virtual (tabela ACPI extra). O núcleo, o UPower e a barra
// enxergam como num notebook. A carga vem de bytes livres da memória do relógio (CMOS), que o roteiro muda com a Athena ligada:
// 0x50 = porcentagem, 0x51 = 1 na tomada
DefinitionBlock ("", "SSDT", 2, "ATHENA", "BATERIA", 0x00000001)
{
    Scope (\_SB)
    {
        OperationRegion (ACMO, SystemIO, 0x70, 0x02)
        Field (ACMO, ByteAcc, NoLock, Preserve) { AIDX, 8, ADAT, 8 }
        IndexField (AIDX, ADAT, ByteAcc, NoLock, Preserve) { Offset (0x50), APCT, 8, AACP, 8 }
        Device (ADP1)
        {
            Name (_HID, "ACPI0003")
            Name (_PCL, Package () { \_SB })
            Method (_PSR, 0) { If (LEqual (AACP, One)) { Return (One) } Return (Zero) }
            Method (_STA, 0) { Return (0x0F) }
        }
        Device (BAT0)
        {
            Name (_HID, EisaId ("PNP0C0A"))
            Name (_UID, One)
            Name (_PCL, Package () { \_SB })
            Method (_STA, 0) { Return (0x1F) }
            Method (_BIF, 0) { Return (Package () { One, 5000, 5000, One, 11400, 500, 250, 10, 10, "Athena", "0001", "LION", "TESTE" }) }
            Method (_BST, 0)
            {
                Store (Package () { One, 900, 0, 11400 }, Local0)
                Store (APCT, Local1)
                If (LGreater (Local1, 100)) { Store (76, Local1) }
                Multiply (Local1, 50, Index (Local0, 2))
                If (LEqual (AACP, One)) { If (LLess (Local1, 100)) { Store (2, Index (Local0, Zero)) } Else { Store (Zero, Index (Local0, Zero)) } }
                Return (Local0)
            }
        }
    }
}
