"""One source for every design token. Screens, boards, JSON and Swift all read this."""
SPACE=[('bind',4,'Lines of one thing','A plan and its small print'),
('pair',8,'A thing and its name','An envelope and “Thank you”'),
('item',12,'Equals in one group','One pen and the next pen'),
('inset',16,'A container and what it holds','Screen edge, card edge'),
('group',24,'One group and the next','Benefits, then plans'),
('section',32,'A new subject','Your letter, then “Write for”'),
('scene',48,'A pause','The end of a list, then the mark')]
S={k:v for k,v,_,_ in SPACE}
RAD=[('paper',4,'Paper, cards, stamps'),('swatch',12,'Small pictures'),('tile',16,'Tiles and choices'),('card',24,'Lists and cards'),('sheet',32,'Sheets')]
R={k:v for k,v,_ in RAD}
SIZE=[('icon',24,'Every line icon'),('touch',44,'Smallest thing to tap'),('button',52,'Main button, list row'),('choice',64,'Plans, toolbar'),('hairline',.5,'Separators'),('ring',2,'The chosen thing')]
Z={k:v for k,v,_ in SIZE}
# role: face, size, Apple line height, weight, italic, Apple text style, job
TYPE=[('display','sans',34,41,700,0,'largeTitle','The screen’s one big line'),('title','sans',28,34,700,0,'title','A screen’s title'),
('heading','sans',22,28,700,0,'title2','A new subject'),('label','sans',17,22,600,0,'headline','Main button, bar title'),
('name','sans',17,22,600,0,'headline','The name of an object'),('voice','sans',17,22,400,1,'body','Describing stationery'),
('body','sans',17,22,400,0,'body','Everything you read or tap'),('note','sans',15,20,400,0,'subheadline','Help under something'),('fine','sans',13,18,400,0,'footnote','Small print')]
Y={t[0]:t for t in TYPE}
# role: light, dark, job
COLOR=[('ground','#F2F2F6','#141416','Behind lists'),('surface','#FFFFFF','#242428','Cards and rows'),('well','#E3E3E9','#0C0C0E','Sunken areas'),
('text','#1D1D1F','#FFFFFF','Main text'),('textQuiet','#63636A','#A9A9B2','Second text'),('separator','#DCDCE1','#3B3C43','Lines between rows'),
('action','#1B55C4','#8FB4FF','What you can tap'),('onAction','#FFFFFF','#0B1E47','Text on the main button'),
('selection','#1B55C4','#1B55C4','Chosen words, always on paper'),('paperLine','#C9CDD8','#C9CDD8','Lines of a table being typed, on paper'),('paperTint','#EEF2FB','#EEF2FB','Small buttons on paper'),
('paperPlace','#DCE5F7','#DCE5F7','An empty place in a formula'),('keyboard','#D6D8DE','#2A2B30','Behind the maths keys'),('keyDigit','#FFFFFF','#5C5D64','Number keys'),('keySign','#EEF2FB','#3A4254','Sign keys'),
('desk','#ECE9E3','#1C1B1A','The foot of a screen, under the letters'),('onDesk','#1D1D1F','#FFFFFF','Text beside the letters'),('onDeskQuiet','#5F5F65','#B4B2AE','Second text beside the letters')]
INK=[('blueBlack','#14213D'),('black','#1B1B1B'),('blue','#1D3FA8'),('claret','#6E1428'),('bottle','#1F3D30'),('sepia','#5A3A1E')]
PAPER=[('ivory','#FFFEFA','#FAF6EC'),('white','#FFFFFF','#FAFAF9'),('cream','#FBF3DC','#F5EACB'),('blush','#FBE9E7','#F6E0DD'),('sky','#E9F1FA','#DDE8F5'),('sage','#EAF1E6','#DEE8D9'),('kraft','#D9BE96','#CDAF83'),('grey','#F6F6F4','#EFEFEC')]
HIGHLIGHTER=[('sun','#FFE264'),('mint','#B5E8B8'),('rose','#FFBFCB'),('sky','#B4DAFA')]
CLOTH=[('thankYou','#2C4A86','#101E40'),('love','#94304A','#3B0713')]
METAL=[('nibLight','#F2DFA6'),('nibDark','#8D7234'),('wax','#841B34')]
# name: y1 blur1 a1 / y2 blur2 a2 , job
DEPTH=[('rest',1,2,.16,4,8,.10,'Paper lying flat'),('control',1,2,.10,4,12,.14,'Buttons over the desk'),('lifted',2,4,.28,12,24,.30,'The letter in your hands')]
MOTION=[('tap',.15,'A press answers'),('change',.25,'A choice changes'),('travel',.4,'A page or sheet moves'),('unfold',.6,'An envelope opens')]
