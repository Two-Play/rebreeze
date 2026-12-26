/*
    Test for the ReBreeze widget style, run by tests/run.sh in a throw-away
    session: opens typical dialogs (input, password, message box) and a
    plain main window, grabs each to a PNG and checks the basics – footer
    band painted, accent button, margins, nothing changed outside dialogs
    (pixel-identical to the base style) and everything undone when the
    style is replaced.

        rebreeze-widgetstyle-test <folder for screenshots> <variant>

    SPDX-License-Identifier: GPL-2.0-or-later
*/
#include <KConfigGroup>
#include <KSharedConfig>

#include <QApplication>
#include <QCheckBox>
#include <QComboBox>
#include <QDialog>
#include <QDialogButtonBox>
#include <QDir>
#include <QEventLoop>
#include <QFileDialog>
#include <QFormLayout>
#include <QHBoxLayout>
#include <QInputDialog>
#include <QLabel>
#include <QLineEdit>
#include <QMainWindow>
#include <QMenuBar>
#include <QMessageBox>
#include <QProxyStyle>
#include <QPushButton>
#include <QStatusBar>
#include <QStyle>
#include <QStyleFactory>
#include <QTimer>
#include <QVBoxLayout>
#include <QSpinBox>
#include <QTextEdit>

#ifdef HAVE_KWIDGETSADDONS
#include <KNewPasswordDialog>
#include <KPasswordDialog>
#endif

#include <cstdio>

using namespace Qt::StringLiterals;

namespace
{
int passed = 0;
int failed = 0;
QString shots;
QString variant;

void check(bool ok, const QString &name, const QString &detail = {})
{
    ok ? ++passed : ++failed;
    std::printf("%s %s %s %s\n", ok ? "PASS" : "FAIL", qPrintable(variant), qPrintable(name), qPrintable(detail));
    std::fflush(stdout);
}

void wait(int ms)
{
    QEventLoop loop;
    QTimer::singleShot(ms, &loop, &QEventLoop::quit);
    loop.exec();
}

int distance(const QColor &a, const QColor &b)
{
    return qAbs(a.red() - b.red()) + qAbs(a.green() - b.green()) + qAbs(a.blue() - b.blue());
}

QString name(const QColor &c)
{
    return c.name();
}

QImage shoot(QWidget *w, const QString &file)
{
    w->show();
    wait(500);
    QImage image = w->grab().toImage();
    const QString path = shots + u'/' + variant + u'-' + file + u".png"_s;
    if (!shots.isEmpty()) {
        image.save(path);
        std::printf("SHOT %s\n", qPrintable(path));
    }
    return image;
}

QColor pixel(const QImage &image, int x, int y)
{
    const qreal dpr = image.devicePixelRatio();
    return image.pixelColor(qRound(x * dpr), qRound(y * dpr));
}

QColor schemeAccent()
{
    const QList<int> rgb = KSharedConfig::openConfig(u"kdeglobals"_s)->group(u"Colors:View"_s).readEntry("DecorationFocus", QList<int>{});
    return rgb.size() >= 3 ? QColor(rgb[0], rgb[1], rgb[2]) : QColor();
}

QPushButton *accentButton(QWidget *dialog)
{
    const auto buttons = dialog->findChildren<QPushButton *>();
    for (QPushButton *b : buttons) {
        if (b->property("_rebreeze_accent").toBool()) {
            return b;
        }
    }
    return nullptr;
}

// a styled dialog: content in the window colour, a different footer band
// to both edges, accent button, 24 px content and 20 px footer margins
void checkStyled(QDialog *dialog, const QString &id)
{
    const QImage image = shoot(dialog, id);
    const int w = dialog->width();
    const int h = dialog->height();
    const QColor window = dialog->palette().color(QPalette::Window);
    const QColor content = pixel(image, 3, 3);
    const QColor footerLeft = pixel(image, 2, h - 3);
    const QColor footerRight = pixel(image, w - 3, h - 3);
    check(distance(content, window) <= 3, id + u" content in the window colour"_s, name(content) + u" vs "_s + name(window));
    check(distance(footerLeft, content) >= 6, id + u" footer band differs from the content"_s, name(footerLeft) + u" vs "_s + name(content));
    check(footerLeft == footerRight, id + u" footer band reaches both edges"_s, name(footerLeft) + u" / "_s + name(footerRight));

    QPushButton *accent = accentButton(dialog);
    check(accent, id + u" has an accent button"_s);
    if (!accent) {
        return;
    }
    const QPoint inDialog = accent->mapTo(dialog, QPoint(4, accent->height() / 2));
    const QColor fill = pixel(image, inDialog.x(), inDialog.y());
    const QColor expected = schemeAccent();
    check(distance(fill, expected) <= 12, id + u" accent button filled with the accent"_s, name(fill) + u" vs "_s + name(expected) + u" ("_s + accent->text() + u')');

    // the buttons: 24 px from the right edge, ~20 px from the bottom (the
    // base style draws its buttons 1 px inside their rectangle)
    const QRect r(accent->parentWidget()->mapTo(dialog, accent->geometry().topLeft()), accent->size());
    int right = 0;
    for (QPushButton *b : accent->parentWidget()->findChildren<QPushButton *>()) {
        if (b->isVisible()) {
            right = qMax(right, b->mapTo(dialog, QPoint(b->width(), 0)).x());
        }
    }
    const int rightMargin = w - right;
    const int bottomMargin = h - r.bottom() - 1;
    check(rightMargin >= 22 && rightMargin <= 26, id + u" buttons 24 px from the right edge"_s, QString::number(rightMargin));
    check(bottomMargin >= 17 && bottomMargin <= 24, id + u" buttons ~20 px from the bottom"_s, QString::number(bottomMargin));
    // the top-left child starts at the content margin
    int left = w;
    int top = h;
    for (QWidget *child : dialog->findChildren<QWidget *>(Qt::FindDirectChildrenOnly)) {
        if (child->isVisible() && !child->isWindow()) {
            left = qMin(left, child->x());
            top = qMin(top, child->y());
        }
    }
    check(left >= 22 && top >= 22, id + u" content 24 px from the edges"_s, QString::number(left) + u'/' + QString::number(top));
}

void checkPlain(QDialog *dialog, const QString &id)
{
    const QImage image = shoot(dialog, id);
    const QColor window = dialog->palette().color(QPalette::Window);
    const QColor bottom = pixel(image, 2, dialog->height() - 3);
    check(distance(bottom, window) <= 3, id + u" left alone (no footer band)"_s, name(bottom) + u" vs "_s + name(window));
    check(!accentButton(dialog), id + u" has no accent button"_s);
}

QDialog *newFolderDialog()
{
    // like KIO's "New Folder" dialog: label, line edit, a hidden message
    // and the button box
    auto *d = new QDialog;
    d->setWindowTitle(u"New Folder"_s);
    auto *layout = new QVBoxLayout(d);
    layout->addWidget(new QLabel(u"Create new folder in:\n/home/test/Documents"_s));
    auto *edit = new QLineEdit(u"New Folder"_s);
    edit->selectAll();
    layout->addWidget(edit);
    auto *message = new QLabel(u"A folder with this name already exists."_s);
    message->hide();
    layout->addWidget(message);
    auto *box = new QDialogButtonBox(QDialogButtonBox::Ok | QDialogButtonBox::Cancel);
    box->button(QDialogButtonBox::Ok)->setText(u"Create"_s);
    layout->addWidget(box);
    d->resize(420, d->sizeHint().height());
    return d;
}

QDialog *wifiDialog()
{
    // like plasma-nm's password dialog: icon and text, a form, a check box
    auto *d = new QDialog;
    d->setWindowTitle(u"Authentication required"_s);
    auto *layout = new QVBoxLayout(d);
    auto *head = new QHBoxLayout;
    auto *icon = new QLabel;
    icon->setPixmap(QIcon::fromTheme(u"dialog-password"_s).pixmap(48));
    head->addWidget(icon, 0, Qt::AlignTop);
    auto *text = new QLabel(u"Authentication required for the wireless network \"TestNet\". Enter the password."_s);
    text->setWordWrap(true);
    head->addWidget(text, 1);
    layout->addLayout(head);
    auto *form = new QFormLayout;
    auto *password = new QLineEdit(u"secret123"_s);
    password->setEchoMode(QLineEdit::Password);
    form->addRow(u"Password:"_s, password);
    form->addRow(QString(), new QCheckBox(u"Show password"_s));
    layout->addLayout(form);
    auto *box = new QDialogButtonBox(QDialogButtonBox::Ok | QDialogButtonBox::Cancel);
    layout->addWidget(box);
    d->resize(460, d->sizeHint().height());
    return d;
}

QDialog *boxInMiddleDialog()
{
    // the box is not the last row: nothing to do
    auto *d = new QDialog;
    d->setWindowTitle(u"Box in the middle"_s);
    auto *layout = new QVBoxLayout(d);
    layout->addWidget(new QLabel(u"Choose:"_s));
    layout->addWidget(new QDialogButtonBox(QDialogButtonBox::Ok | QDialogButtonBox::Cancel));
    layout->addWidget(new QLabel(u"A note below the buttons."_s));
    return d;
}

// the minimum size: about 400 x 184 at a 10 pt font
void checkMinimumSize(QDialog *dialog, const QString &id)
{
    const QFont font = dialog->font();
    const qreal scale = qMax(0.75, font.pointSizeF() > 0 ? font.pointSizeF() / 10.0 : font.pixelSize() / 13.333);
    const int width = qRound(400 * scale);
    const int height = qRound(184 * scale);
    check(dialog->width() >= width - 2 && dialog->height() >= height, id + u" at least "_s + QString::number(width) + u'x' + QString::number(height),
          QString::number(dialog->width()) + u'x' + QString::number(dialog->height()));
}

// like kdialog --password "Password:" (a short prompt)
QDialog *kdialogPassword()
{
#ifdef HAVE_KWIDGETSADDONS
    auto *d = new KPasswordDialog;
    d->setPrompt(u"Password:"_s);
#else
    auto *d = new QInputDialog;
    d->setTextEchoMode(QLineEdit::Password);
    d->setLabelText(u"Password:"_s);
#endif
    d->setWindowTitle(u"kdialog"_s);
    return d;
}

// like kdialog --inputbox "Name:"
QInputDialog *kdialogInput()
{
    auto *d = new QInputDialog;
    d->setWindowTitle(u"kdialog"_s);
    d->setLabelText(u"Name:"_s);
    return d;
}

// like kdialog --textinputbox: a label and a text area
QDialog *kdialogTextInput()
{
    auto *d = new QDialog;
    d->setWindowTitle(u"kdialog"_s);
    auto *layout = new QVBoxLayout(d);
    layout->addWidget(new QLabel(u"Comment:"_s));
    auto *edit = new QTextEdit;
    edit->setPlainText(u"A few lines of text\nin a text area."_s);
    layout->addWidget(edit);
    layout->addWidget(new QDialogButtonBox(QDialogButtonBox::Ok | QDialogButtonBox::Cancel));
    return d;
}

struct Controls {
    QDialog *dialog;
    QLineEdit *normal, *hovered, *focused, *disabled, *readOnly;
    QSpinBox *spin;
    QComboBox *editable, *combo;
    QPushButton *button, *buttonHovered, *buttonDisabled;
    QTextEdit *text;
};

// every control in every state the style draws
Controls controlsDialog()
{
    Controls c;
    c.dialog = new QDialog;
    c.dialog->setWindowTitle(u"Controls"_s);
    auto *layout = new QVBoxLayout(c.dialog);
    auto *form = new QFormLayout;
    c.normal = new QLineEdit(u"Normal"_s);
    c.hovered = new QLineEdit(u"Hovered"_s);
    c.focused = new QLineEdit(u"Focused"_s);
    c.disabled = new QLineEdit(u"Disabled"_s);
    c.disabled->setEnabled(false);
    c.readOnly = new QLineEdit(u"Read-only"_s);
    c.readOnly->setReadOnly(true);
    c.spin = new QSpinBox;
    c.spin->setValue(42);
    c.editable = new QComboBox;
    c.editable->setEditable(true);
    c.editable->addItems({u"Editable"_s, u"Second"_s});
    c.combo = new QComboBox;
    c.combo->addItems({u"Combo box (hovered)"_s, u"Second"_s});
    form->addRow(u"Text field:"_s, c.normal);
    form->addRow(u"Hovered:"_s, c.hovered);
    form->addRow(u"Focused:"_s, c.focused);
    form->addRow(u"Disabled:"_s, c.disabled);
    form->addRow(u"Read-only:"_s, c.readOnly);
    form->addRow(u"Spin box:"_s, c.spin);
    form->addRow(u"Editable:"_s, c.editable);
    form->addRow(u"Combo box:"_s, c.combo);
    layout->addLayout(form);
    auto *row = new QHBoxLayout;
    c.button = new QPushButton(u"Button"_s);
    c.buttonHovered = new QPushButton(u"Hovered"_s);
    c.buttonDisabled = new QPushButton(u"Disabled"_s);
    c.buttonDisabled->setEnabled(false);
    row->addWidget(c.button);
    row->addWidget(c.buttonHovered);
    row->addWidget(c.buttonDisabled);
    row->addStretch();
    layout->addLayout(row);
    layout->addWidget(new QCheckBox(u"Check box"_s));
    c.text = new QTextEdit;
    c.text->setPlainText(u"Text area"_s);
    c.text->setFixedHeight(60);
    layout->addWidget(c.text);
    auto *box = new QDialogButtonBox(QDialogButtonBox::Ok | QDialogButtonBox::Cancel);
    box->button(QDialogButtonBox::Ok)->setEnabled(false);
    layout->addWidget(box);
    return c;
}

QColor fieldFill(const QPalette &palette)
{
    const QColor window = palette.color(QPalette::Window);
    const bool dark = window.lightnessF() < 0.5;
    const QColor over = dark ? QColor(255, 255, 255) : QColor(255, 255, 255);
    const qreal a = dark ? 0.05 : 0.85;
    return QColor::fromRgbF(window.redF() + (over.redF() - window.redF()) * a, window.greenF() + (over.greenF() - window.greenF()) * a,
                            window.blueF() + (over.blueF() - window.blueF()) * a);
}

void hover(QWidget *w)
{
    w->setAttribute(Qt::WA_UnderMouse, true);
    w->update();
}

QMainWindow *mainWindow()
{
    auto *w = new QMainWindow;
    w->setWindowTitle(u"Main window"_s);
    w->menuBar()->addMenu(u"&File"_s);
    w->menuBar()->addMenu(u"&Edit"_s);
    auto *central = new QWidget;
    auto *layout = new QVBoxLayout(central);
    layout->addWidget(new QLabel(u"A window that is not a dialog stays plain Breeze."_s));
    layout->addWidget(new QLineEdit(u"Some text"_s));
    auto *row = new QHBoxLayout;
    auto *def = new QPushButton(u"Default"_s);
    def->setDefault(true);
    row->addWidget(def);
    row->addWidget(new QPushButton(u"Button"_s));
    auto *combo = new QComboBox;
    combo->addItems({u"First"_s, u"Second"_s});
    row->addWidget(combo);
    layout->addLayout(row);
    layout->addWidget(new QCheckBox(u"A check box"_s));
    layout->addStretch();
    // a button box outside a dialog is not touched either
    layout->addWidget(new QDialogButtonBox(QDialogButtonBox::Ok | QDialogButtonBox::Cancel));
    w->setCentralWidget(central);
    w->statusBar()->showMessage(u"Ready"_s);
    w->resize(480, 300);
    return w;
}

QInputDialog *textDialog()
{
    auto *d = new QInputDialog;
    d->setWindowTitle(u"Rename"_s);
    d->setInputMode(QInputDialog::TextInput);
    d->setLabelText(u"New name:"_s);
    d->setTextValue(u"Holiday photo.jpg"_s);
    return d;
}
}

int main(int argc, char **argv)
{
    QApplication::setCursorFlashTime(0); // no blinking cursor in the comparisons
    QApplication app(argc, argv);
    shots = argc > 1 ? QString::fromLocal8Bit(argv[1]) : QString();
    variant = argc > 2 ? QString::fromLocal8Bit(argv[2]) : u"test"_s;
    if (!shots.isEmpty()) {
        QDir().mkpath(shots);
    }

    // kdeglobals [KDE] widgetStyle=ReBreeze in the test configuration
    const bool fromConfig = app.style()->inherits("ReBreezeStyle");
    check(fromConfig, u"style loaded from kdeglobals"_s, QString::fromLatin1(app.style()->metaObject()->className()));
    if (!fromConfig) {
        QStyle *style = QStyleFactory::create(u"ReBreeze"_s);
        if (!style) {
            check(false, u"ReBreeze style plugin found"_s, QStyleFactory::keys().join(u','));
            std::printf("RESULT %d passed, %d failed\n", passed, failed);
            return 1;
        }
        QApplication::setStyle(style);
    }
    const QString baseName = QString::fromLatin1(qobject_cast<QProxyStyle *>(app.style())->baseStyle()->metaObject()->className());
    // Breeze, or the one REBREEZE_BASE_STYLE names (e.g. Klassy)
    const QString baseKey = qEnvironmentVariable("REBREEZE_BASE_STYLE", u"Breeze"_s);
    check(baseName.contains(baseKey, Qt::CaseInsensitive), u"base style is "_s + baseKey, baseName);

    // ---- dialogs -----------------------------------------------------------
    QInputDialog *text = textDialog();
    checkStyled(text, u"input-text"_s);

    auto *number = new QInputDialog;
    number->setWindowTitle(u"Print"_s);
    number->setInputMode(QInputDialog::IntInput);
    number->setLabelText(u"Number of copies:"_s);
    number->setIntRange(1, 99);
    number->setIntValue(2);
    checkStyled(number, u"input-int"_s);
    number->deleteLater();

    QDialog *folder = newFolderDialog();
    checkStyled(folder, u"new-folder"_s);
    folder->deleteLater();

#ifdef HAVE_KWIDGETSADDONS
    auto *wallet = new KPasswordDialog;
    wallet->setWindowTitle(u"KDE Wallet Service"_s);
    wallet->setPrompt(u"The application 'Test' has requested to open the wallet 'kdewallet'. Please enter the password for this wallet below."_s);
    wallet->setIcon(QIcon::fromTheme(u"kwalletmanager"_s));
    wallet->setPassword(u"secret123"_s);
    checkStyled(wallet, u"kpassworddialog"_s);
    wallet->deleteLater();

    auto *newPassword = new KNewPasswordDialog;
    newPassword->setWindowTitle(u"New Wallet"_s);
    newPassword->setPrompt(u"Choose a password for the new wallet 'test'."_s);
    checkStyled(newPassword, u"knewpassworddialog"_s);
    newPassword->deleteLater();
#else
    std::printf("SKIP KPasswordDialog: KF6WidgetsAddons headers missing\n");
#endif

    QDialog *wifi = wifiDialog();
    checkStyled(wifi, u"wifi-password"_s);
    wifi->deleteLater();

    auto *question = new QMessageBox(QMessageBox::Question, u"Delete"_s, u"Do you really want to delete \"Holiday photo.jpg\"?"_s,
                                     QMessageBox::Yes | QMessageBox::No);
    question->setInformativeText(u"It is moved to the trash."_s);
    checkStyled(question, u"messagebox"_s);
    question->deleteLater();

    // ---- kdialog-like dialogs: minimum size --------------------------------
    QDialog *password = kdialogPassword();
    checkStyled(password, u"kdialog-password"_s);
    checkMinimumSize(password, u"kdialog-password"_s);
    password->deleteLater();

    QInputDialog *input = kdialogInput();
    checkStyled(input, u"kdialog-input"_s);
    checkMinimumSize(input, u"kdialog-input"_s);
    input->deleteLater();

    QDialog *textInput = kdialogTextInput();
    checkStyled(textInput, u"kdialog-textinput"_s);
    checkMinimumSize(textInput, u"kdialog-textinput"_s);
    {
        auto *edit = textInput->findChild<QTextEdit *>();
        const QImage image = textInput->grab().toImage();
        const QPoint p = edit->mapTo(textInput, QPoint(edit->width() - 30, edit->height() - 8));
        const QColor got = pixel(image, p.x(), p.y());
        check(distance(got, fieldFill(textInput->palette())) <= 6, u"kdialog-textinput text area in the field colour"_s,
              name(got) + u" vs "_s + name(fieldFill(textInput->palette())));
    }
    textInput->deleteLater();

    // ---- the controls in their states -------------------------------------
    Controls c = controlsDialog();
    c.dialog->show();
    wait(300);
    c.focused->setFocus();
    hover(c.hovered);
    hover(c.buttonHovered);
    hover(c.combo);
    checkMinimumSize(c.dialog, u"controls"_s);
    {
        const QImage image = shoot(c.dialog, u"controls"_s);
        const QPalette palette = c.dialog->palette();
        const QColor fill = fieldFill(palette);
        const QColor acc = schemeAccent();
        auto at = [&](QWidget *w, int x, int y) {
            const QPoint p = w->mapTo(c.dialog, QPoint(x < 0 ? w->width() + x : x, y < 0 ? w->height() + y : y));
            return pixel(image, p.x(), p.y());
        };
        // inside the field, right of the text
        const QColor inside = at(c.normal, -12, c.normal->height() / 2);
        check(distance(inside, fill) <= 6, u"controls text field in the field colour"_s, name(inside) + u" vs "_s + name(fill));
        const QColor bar = at(c.focused, c.focused->width() / 2, -1);
        check(distance(bar, acc) <= 24, u"controls focused field has the accent bar"_s, name(bar) + u" vs "_s + name(acc));
        const QColor noBar = at(c.normal, c.normal->width() / 2, -1);
        check(distance(noBar, acc) > 60, u"controls unfocused field has no accent bar"_s, name(noBar));
        const QColor edge = at(c.normal, 0, c.normal->height() / 2);
        const QColor edgeHover = at(c.hovered, 0, c.hovered->height() / 2);
        check(distance(edge, edgeHover) >= 12, u"controls hovered field has a stronger line"_s, name(edge) + u" vs "_s + name(edgeHover));
        const QColor disabled = at(c.disabled, -12, c.disabled->height() / 2);
        check(distance(disabled, palette.color(QPalette::Window)) < distance(fill, palette.color(QPalette::Window)) || distance(fill, palette.color(QPalette::Window)) <= 6,
              u"controls disabled field is faded"_s, name(disabled));
        const QColor spin = at(c.spin, 6, c.spin->height() / 2);
        check(distance(spin, fill) <= 6, u"controls spin box in the field colour"_s, name(spin) + u" vs "_s + name(fill));
        const QColor editable = at(c.editable, c.editable->width() / 2, 4);
        check(distance(editable, fill) <= 6, u"controls editable combo box in the field colour"_s, name(editable) + u" vs "_s + name(fill));
        const QColor button = at(c.button, 6, c.button->height() / 2);
        const QColor buttonHover = at(c.buttonHovered, 6, c.buttonHovered->height() / 2);
        check(distance(button, buttonHover) >= 6, u"controls hovered button has the soft fill"_s, name(button) + u" vs "_s + name(buttonHover));
        const QColor hoverLine = at(c.buttonHovered, c.buttonHovered->width() / 2, 1);
        check(distance(hoverLine, acc) > 60, u"controls hovered button has no accent outline"_s, name(hoverLine));
        QPushButton *ok = accentButton(c.dialog);
        check(ok && !ok->isEnabled(), u"controls disabled OK is still the accent button"_s);
        if (ok) {
            const QColor faded = at(ok, 4, ok->height() / 2);
            const QColor window = palette.color(QPalette::Window);
            const QColor expected = QColor::fromRgbF(window.redF() + (acc.redF() - window.redF()) * 0.35,
                                                     window.greenF() + (acc.greenF() - window.greenF()) * 0.35,
                                                     window.blueF() + (acc.blueF() - window.blueF()) * 0.35);
            check(distance(faded, expected) <= 12, u"controls disabled accent button is faded accent"_s, name(faded) + u" vs "_s + name(expected));
        }
    }
    // the accent button hovered
    if (QPushButton *ok = accentButton(c.dialog)) {
        ok->setEnabled(true);
        hover(ok);
        shoot(c.dialog, u"controls-accent-hover"_s);
    }
    c.dialog->close();

    // ---- dialogs that stay as they are ------------------------------------
    QDialog *middle = boxInMiddleDialog();
    checkPlain(middle, u"box-in-middle"_s);
    middle->deleteLater();

    auto *files = new QFileDialog(nullptr, u"Open"_s, qEnvironmentVariable("REBREEZE_TEST_FILES", QDir::tempPath()));
    files->setOption(QFileDialog::DontUseNativeDialog);
    files->resize(640, 420);
    checkPlain(files, u"filedialog"_s);
    files->deleteLater();

    QMainWindow *styledMain = mainWindow();
    const QImage styledImage = shoot(styledMain, u"mainwindow"_s);
    check(!accentButton(styledMain), u"main window has no accent button"_s);
    styledMain->close();
    wait(200);

    // ---- replace the style: everything undone -----------------------------
    const QMargins before = text->layout()->contentsMargins();
    QStyle *plain = QStyleFactory::create(baseKey);
    QApplication::setStyle(plain);
    wait(300);
    // QInputDialog builds its layout when it is shown first
    QInputDialog *fresh = textDialog();
    fresh->show();
    wait(300);
    const QMargins expected = fresh->layout()->contentsMargins();
    const QMargins after = text->layout()->contentsMargins();
    auto str = [](const QMargins &m) {
        return u"%1,%2,%3,%4"_s.arg(m.left()).arg(m.top()).arg(m.right()).arg(m.bottom());
    };
    check(after == expected && before != expected, u"unpolish restores the margins"_s,
          str(before) + u" -> "_s + str(after) + u" (plain: "_s + str(expected) + u')');
    checkPlain(text, u"input-text-unpolished"_s);
    {
        auto *box = text->findChild<QDialogButtonBox *>();
        const QSize m = text->minimumSize();
        const QSize f = fresh->minimumSize();
        check(box && box->minimumWidth() == 0 && m == f, u"unpolish restores the minimum size"_s,
              u"%1x%2 (plain: %3x%4), box %5"_s.arg(m.width()).arg(m.height()).arg(f.width()).arg(f.height()).arg(box ? box->minimumWidth() : -1));
    }
    shoot(fresh, u"input-text-breeze"_s);
    {
        Controls plainControls = controlsDialog();
        plainControls.dialog->show();
        wait(300);
        plainControls.focused->setFocus();
        hover(plainControls.hovered);
        hover(plainControls.buttonHovered);
        hover(plainControls.combo);
        shoot(plainControls.dialog, u"controls-breeze"_s);
        plainControls.dialog->close();
    }
    fresh->close();
    text->close();

    QMainWindow *plainMain = mainWindow();
    const QImage plainImage = shoot(plainMain, u"mainwindow-breeze"_s);
    int differing = 0;
    if (plainImage.size() == styledImage.size()) {
        for (int y = 0; y < plainImage.height(); ++y) {
            for (int x = 0; x < plainImage.width(); ++x) {
                differing += plainImage.pixel(x, y) != styledImage.pixel(x, y);
            }
        }
    } else {
        differing = -1;
    }
    check(differing == 0, u"main window pixel-identical to plain "_s + baseKey,
          differing < 0 ? u"sizes differ"_s : QString::number(differing) + u" pixels differ"_s);

    std::printf("RESULT %s %d passed, %d failed\n", qPrintable(variant), passed, failed);
    return failed ? 1 : 0;
}
