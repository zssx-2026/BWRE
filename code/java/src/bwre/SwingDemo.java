package bwre;

import javax.swing.JFrame;
import javax.swing.JPanel;
import javax.swing.SwingUtilities;
import java.awt.Color;
import java.awt.Dimension;
import java.awt.Font;
import java.awt.Graphics;
import java.awt.Graphics2D;
import java.awt.Point;
import java.awt.Rectangle;
import java.awt.RenderingHints;
import java.awt.event.MouseAdapter;
import java.awt.event.MouseEvent;
import java.awt.event.MouseMotionAdapter;
import java.util.LinkedHashMap;
import java.util.Map;

/**
 * SPEC §10 native front end: an undecorated JFrame that paints the BWRE layout itself
 * and implements move / 8-way resize / minimize / maximize / close / tab / splitter
 * interactions. The geometry and the splitter permille math are the same code the
 * canonical engine uses.
 */
public final class SwingDemo extends JPanel {
    private final Scene sc;
    private final Map<String, Integer> ratios = new LinkedHashMap<>();
    private String state;
    private int activeTab;
    private int menu;
    private boolean active;
    private JFrame frame;
    private Rectangle savedBounds;
    private String dragMode;
    private String dragEdge;
    private Point dragOrigin;
    private Rectangle dragBounds;
    private String hoverToken = "";

    private SwingDemo(Scene sc) {
        this.sc = sc;
        this.state = sc.state;
        this.activeTab = sc.activeTab;
        this.menu = sc.menuOpen;
        this.active = sc.active != 0;
        for (Layout.Split s : Layout.compute(sc, null).splits()) ratios.put(s.id(), s.ratio());
        setPreferredSize(new Dimension(sc.w, sc.h));
        setOpaque(true);
        addMouseListener(new MouseAdapter() {
            @Override public void mousePressed(MouseEvent e) { onPress(e); }
            @Override public void mouseReleased(MouseEvent e) { dragMode = null; }
            @Override public void mouseClicked(MouseEvent e) {
                if (e.getClickCount() == 2) onDoubleClick(e);
            }
        });
        addMouseMotionListener(new MouseMotionAdapter() {
            @Override public void mouseDragged(MouseEvent e) { onDrag(e); }
            @Override public void mouseMoved(MouseEvent e) {
                String tok = hit(e.getX(), e.getY());
                if (!tok.equals(hoverToken)) { hoverToken = tok; repaint(); }
            }
        });
    }

    public static void open(Scene sc) {
        SwingUtilities.invokeLater(() -> {
            JFrame f = new JFrame(sc.title);
            f.setUndecorated(true); // no OS caption/border: the app paints every pixel
            SwingDemo panel = new SwingDemo(sc);
            panel.frame = f;
            f.setContentPane(panel);
            f.pack();
            f.setLocationRelativeTo(null);
            f.setDefaultCloseOperation(JFrame.EXIT_ON_CLOSE);
            f.setVisible(true);
        });
    }

    private Layout.Result layoutNow() { return Layout.compute(sc, ratios); }

    private String hit(int x, int y) {
        return HitTest.hit(sc, layoutNow(), x, y, state, menu);
    }

    private void onPress(MouseEvent e) {
        String tok = hit(e.getX(), e.getY());
        active = true;
        if (menu != 0 && !tok.startsWith("menu")) {
            menu = 0;
            tok = hit(e.getX(), e.getY());
        }
        dragMode = null;
        dragEdge = null;
        dragOrigin = e.getLocationOnScreen();
        dragBounds = frame.getBounds();
        if (tok.equals("caption") || tok.equals("tabstrip")) {
            dragMode = "move";
        } else if (tok.startsWith("resize.")) {
            dragMode = "resize";
            dragEdge = tok.substring(7);
        } else if (tok.equals("button.min")) {
            frame.setState(JFrame.ICONIFIED);
        } else if (tok.equals("button.max")) {
            toggleMaximize();
        } else if (tok.equals("button.close")) {
            frame.dispose();
            System.exit(0);
        } else if (tok.startsWith("tabclose.")) {
            int i = Integer.parseInt(tok.substring(9));
            if (i < sc.tabs.size()) sc.tabs.remove(i);
            activeTab = Layout.clamp(activeTab, 0, Math.max(0, sc.tabs.size() - 1));
        } else if (tok.startsWith("tab.")) {
            activeTab = Integer.parseInt(tok.substring(4));
        } else if (tok.startsWith("splitter.")) {
            dragMode = "splitter";
            dragEdge = tok.substring(9);
        } else if (tok.startsWith("menu.")) {
            menu = 0;
        }
        repaint();
    }

    private void onDrag(MouseEvent e) {
        if (dragMode == null) return;
        Point p = e.getLocationOnScreen();
        int dx = p.x - dragOrigin.x, dy = p.y - dragOrigin.y;
        switch (dragMode) {
            case "move" -> frame.setLocation(dragBounds.x + dx, dragBounds.y + dy);
            case "resize" -> {
                Rectangle b = new Rectangle(dragBounds);
                String edge = dragEdge;
                if (edge.contains("w")) { b.x += dx; b.width -= dx; }
                if (edge.contains("e")) b.width += dx;
                if (edge.contains("n")) { b.y += dy; b.height -= dy; }
                if (edge.contains("s")) b.height += dy;
                if (b.width < 320) {
                    if (edge.contains("w")) b.x = dragBounds.x + dragBounds.width - 320;
                    b.width = 320;
                }
                if (b.height < 200) {
                    if (edge.contains("n")) b.y = dragBounds.y + dragBounds.height - 200;
                    b.height = 200;
                }
                frame.setBounds(b);
            }
            case "splitter" -> {
                for (Layout.Split s : layoutNow().splits()) {
                    if (!s.id().equals(dragEdge)) continue;
                    int pos = s.axis().equals("h") ? e.getX() - s.rect().x() : e.getY() - s.rect().y();
                    int ratio = Layout.clamp(
                            Math.floorDiv(1000 * pos + Math.floorDiv(s.avail(), 2), s.avail()), 200, 800);
                    ratios.put(s.id(), ratio);
                }
                repaint();
            }
            default -> { }
        }
    }

    private void onDoubleClick(MouseEvent e) {
        String tok = hit(e.getX(), e.getY());
        if (tok.equals("caption") || tok.equals("tabstrip")) toggleMaximize();
    }

    private void toggleMaximize() {
        if (state.equals("maximized")) {
            state = "normal";
            frame.setExtendedState(JFrame.NORMAL);
            if (savedBounds != null) frame.setBounds(savedBounds);
        } else {
            state = "maximized";
            savedBounds = frame.getBounds();
            frame.setExtendedState(JFrame.MAXIMIZED_BOTH);
        }
        repaint();
    }

    private Color color(String key) {
        String v = sc.theme.get(key);
        if (v == null || v.length() != 7 || v.charAt(0) != '#') return Color.GRAY;
        try {
            return new Color(Integer.parseInt(v.substring(1), 16));
        } catch (NumberFormatException ex) {
            return Color.GRAY;
        }
    }

    @Override
    protected void paintComponent(Graphics g0) {
        super.paintComponent(g0);
        Graphics2D g = (Graphics2D) g0;
        g.setRenderingHint(RenderingHints.KEY_ANTIALIASING, RenderingHints.VALUE_ANTIALIAS_ON);
        g.setRenderingHint(RenderingHints.KEY_TEXT_ANTIALIASING, RenderingHints.VALUE_TEXT_ANTIALIAS_ON);
        Layout.Result L = layoutNow();
        Layout.Metrics m = L.metrics();
        g.setColor(color("bg"));
        g.fillRect(0, 0, getWidth(), getHeight());
        for (Layout.Rect r : L.rects()) {
            Color fill = fillFor(r);
            if (fill == null) continue;
            g.setColor(fill);
            g.fillRect(r.x(), r.y(), r.w(), r.h());
        }
        g.setFont(new Font(Font.SANS_SERIF, Font.PLAIN, 12));
        g.setColor(color("text"));

        // title bar text + glyphs
        Layout.Rect titlebar = find(L, "titlebar");
        g.setFont(new Font(Font.SANS_SERIF, Font.BOLD, 12));
        g.drawString(clip(g, sc.title, titlebar.w() - 3 * m.btnW() - 24), 12,
                titlebar.y() + titlebar.h() / 2 + 4);
        g.setFont(new Font(Font.SANS_SERIF, Font.PLAIN, 12));
        for (String id : new String[]{"button.min", "button.max", "button.close"}) {
            Layout.Rect r = find(L, id);
            if (r == null) continue;
            g.setColor(color("text"));
            glyph(g, id, r);
        }

        // tabs
        for (int i = 0; i < sc.tabs.size(); i++) {
            Layout.Rect t = find(L, "tab." + i);
            Layout.Rect c = find(L, "tabclose." + i);
            if (t == null) continue;
            g.setColor(i == activeTab ? color("text") : color("btnHover"));
            g.drawString(clip(g, sc.tabs.get(i), t.w() - 30), t.x() + 8, t.y() + t.h() / 2 + 4);
            if (c != null) {
                g.setColor(color("text"));
                int cx = c.x() + c.w() / 2, cy = c.y() + c.h() / 2;
                g.drawLine(cx - 4, cy - 4, cx + 4, cy + 4);
                g.drawLine(cx + 4, cy - 4, cx - 4, cy + 4);
            }
        }

        // panel headers
        for (Layout.Rect r : L.rects()) {
            if (!"panelheader".equals(r.role())) continue;
            g.setColor(color("text"));
            g.drawString(clip(g, r.id().substring(12), r.w() - 16), r.x() + 8, r.y() + r.h() / 2 + 4);
        }

        // status bar
        Layout.Rect sb = find(L, "statusbar");
        g.setColor(color("btnHover"));
        g.drawString("BWRE/1 - java (Swing)   state=" + state + "   tab=" + activeTab
                + "   active=" + (active ? 1 : 0), 10, sb.y() + sb.h() / 2 + 4);

        // menu overlay
        if (menu != 0) {
            Layout.Rect mr = find(L, "menu");
            if (mr != null) {
                g.setColor(color("border"));
                g.drawRect(mr.x(), mr.y(), mr.w() - 1, mr.h() - 1);
                for (int i = 0; i < sc.menuItems.size(); i++) {
                    Layout.Rect it = find(L, "menu." + i);
                    if (it == null) continue;
                    g.setColor(color("text"));
                    g.drawString(sc.menuItems.get(i), it.x() + 12, it.y() + it.h() / 2 + 4);
                }
            }
        }

        g.setColor(color("border"));
        g.drawRect(0, 0, sc.w - 1, sc.h - 1);
    }

    private Color fillFor(Layout.Rect r) {
        String role = r.role();
        switch (role) {
            case "frame", "docarea":
                return null;
            case "titlebar", "tabstrip", "statusbar", "menu", "menuitem":
                return color("chrome");
            case "button":
                return r.id().equals(hoverToken) ? color("btnHover") : color("chrome");
            case "tab": {
                int i = Integer.parseInt(r.id().substring(4));
                return i == activeTab ? color("tabActive") : color("tabIdle");
            }
            case "tabclose":
                return null;
            case "panel":
                return color("panel");
            case "panelheader":
                return color("panelHeader");
            case "splitter":
                return color("bg");
            default:
                return null;
        }
    }

    private void glyph(Graphics2D g, String id, Layout.Rect r) {
        int cx = r.x() + r.w() / 2, cy = r.y() + r.h() / 2;
        switch (id) {
            case "button.min" -> g.drawLine(cx - 5, cy, cx + 5, cy);
            case "button.max" -> g.drawRect(cx - 5, cy - 5, 10, 10);
            case "button.close" -> {
                g.drawLine(cx - 5, cy - 5, cx + 5, cy + 5);
                g.drawLine(cx + 5, cy - 5, cx - 5, cy + 5);
            }
            default -> { }
        }
    }

    private String clip(Graphics2D g, String text, int width) {
        if (g.getFontMetrics().stringWidth(text) <= width) return text;
        String s = text;
        while (s.length() > 1 && g.getFontMetrics().stringWidth(s + "...") > width) s = s.substring(0, s.length() - 1);
        return s + "...";
    }

    private static Layout.Rect find(Layout.Result L, String id) {
        for (Layout.Rect r : L.rects()) if (r.id().equals(id)) return r;
        return null;
    }
}