/* Programa de teste da Athena OS: uma janela do Windows com ícone próprio (roda pelo Wine). */
#include <windows.h>
static LRESULT CALLBACK proc(HWND h, UINT m, WPARAM w, LPARAM l)
{
    if (m == WM_PAINT) {
        PAINTSTRUCT ps; HDC dc = BeginPaint(h, &ps); RECT r; GetClientRect(h, &r);
        DrawTextW(dc, L"Olá! Este é um programa do Windows rodando na Athena OS.", -1, &r, DT_CENTER | DT_VCENTER | DT_SINGLELINE);
        EndPaint(h, &ps); return 0;
    }
    if (m == WM_DESTROY) { PostQuitMessage(0); return 0; }
    return DefWindowProcW(h, m, w, l);
}
int WINAPI WinMain(HINSTANCE i, HINSTANCE p, LPSTR c, int s)
{
    WNDCLASSW wc = {0};
    wc.lpfnWndProc = proc; wc.hInstance = i; wc.lpszClassName = L"OlaAthena";
    wc.hIcon = LoadIconW(i, MAKEINTRESOURCEW(1)); wc.hCursor = LoadCursor(NULL, IDC_ARROW);
    wc.hbrBackground = (HBRUSH)(COLOR_WINDOW + 1);
    RegisterClassW(&wc);
    HWND h = CreateWindowW(L"OlaAthena", L"Olá Windows", WS_OVERLAPPEDWINDOW, 200, 200, 520, 220, NULL, NULL, i, NULL);
    ShowWindow(h, s); UpdateWindow(h);
    MSG msg; while (GetMessageW(&msg, NULL, 0, 0)) { TranslateMessage(&msg); DispatchMessageW(&msg); }
    return 0;
}
